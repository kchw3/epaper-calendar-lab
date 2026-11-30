[CmdletBinding()]
param(
    [ValidateRange(1, 300)]
    [int] $Seconds = 25,
    [string] $Name,
    [string] $Address,
    [switch] $Gatt,
    [ValidateNotNullOrEmpty()]
    [string] $ImagePath,
    [switch] $RestoreCalendar,
    [switch] $ValidateImage
)

$ErrorActionPreference = 'Stop'
$displayOperation = $ImagePath -or $RestoreCalendar
if (($ImagePath -and $RestoreCalendar) -or ($Gatt -and $displayOperation)) {
    throw 'Choose only one of -Gatt, -ImagePath or -RestoreCalendar.'
}
if ($ValidateImage -and -not $ImagePath) {
    throw '-ValidateImage requires -ImagePath.'
}
if ($displayOperation -and -not $ValidateImage -and -not $Address) {
    throw 'Display operations require an explicit -Address from a recent scan.'
}
if ($Gatt -and -not $Name -and -not $Address) {
    throw 'For GATT discovery, specify the exact local name with -Name or the observed address with -Address.'
}
if ($Address -and $Address -notmatch '^(?:[0-9a-f]{2}[:-]){5}[0-9a-f]{2}$|^[0-9a-f]{12}$') {
    throw 'Supply a 12-digit Bluetooth address, optionally separated by colons or hyphens.'
}
if ($PSVersionTable.PSEdition -ne 'Desktop') {
    throw 'Run this script with Windows PowerShell 5.1 (powershell.exe).'
}
Add-Type -AssemblyName System.Runtime.WindowsRuntime
$sdk = Join-Path ${env:ProgramFiles(x86)} 'Windows Kits\10\UnionMetadata'
$metadata = Get-ChildItem -LiteralPath $sdk -Directory |
    Sort-Object { try { [version] $_.Name } catch { [version] '0.0' } } -Descending |
    ForEach-Object { Join-Path $_.FullName 'Windows.winmd' } |
    Where-Object { Test-Path -LiteralPath $_ } |
    Select-Object -First 1
if (-not $metadata) { throw 'Windows SDK metadata (Windows.winmd) was not found.' }

$source = @'
using System;
using System.Collections.Concurrent;
using System.Threading;
using System.Threading.Tasks;
using Windows.Devices.Bluetooth;
using Windows.Devices.Bluetooth.Advertisement;
using Windows.Devices.Bluetooth.GenericAttributeProfile;
using Windows.Storage.Streams;

public static class CalendarScan
{
    public static string SectionHex(BluetoothLEAdvertisementDataSection section)
    {
        return BufferHex(section.Data);
    }

    private static string BufferHex(IBuffer buffer)
    {
        using (var reader = DataReader.FromBuffer(buffer))
        {
            var bytes = new byte[buffer.Length];
            reader.ReadBytes(bytes);
            return BitConverter.ToString(bytes).Replace("-", "");
        }
    }

    public static async Task Inspect(ulong address, BluetoothAddressType addressType,
        bool displayOperation, byte[][] planes)
    {
        var epdService = new Guid("62750001-d828-918d-fb46-b6c11c675aec");
        using (var timeout = new CancellationTokenSource(TimeSpan.FromSeconds(displayOperation ? 240 : 40)))
        using (var device = await BluetoothLEDevice.FromBluetoothAddressAsync(address, addressType).AsTask(timeout.Token))
        {
            if (device == null)
                throw new InvalidOperationException("WinRT could not open the scanned device.");

            var discovery = await device.GetGattServicesAsync(BluetoothCacheMode.Uncached).AsTask(timeout.Token);
            Console.WriteLine("gatt_services_status=" + discovery.Status);
            if (discovery.Status != GattCommunicationStatus.Success)
                throw new InvalidOperationException("GATT service discovery failed: " + discovery.Status);

            try
            {
                foreach (var service in discovery.Services)
                {
                    if (displayOperation)
                    {
                        if (service.Uuid != epdService)
                            continue;
                        await CalendarDisplay.Run(service, planes, timeout.Token);
                        return;
                    }

                    Console.WriteLine("service={0} handle=0x{1:X4}", service.Uuid, service.AttributeHandle);
                    var characteristics = await service.GetCharacteristicsAsync(BluetoothCacheMode.Uncached).AsTask(timeout.Token);
                    Console.WriteLine("characteristic_discovery_status=" + characteristics.Status);
                    if (characteristics.Status != GattCommunicationStatus.Success)
                        continue;

                    foreach (var characteristic in characteristics.Characteristics)
                    {
                        Console.WriteLine("characteristic={0} handle=0x{1:X4} properties={2}",
                            characteristic.Uuid, characteristic.AttributeHandle, characteristic.CharacteristicProperties);
                        if (service.Uuid != epdService || characteristic.Uuid != CalendarDisplay.AppVersion ||
                            (characteristic.CharacteristicProperties & GattCharacteristicProperties.Read) == 0)
                            continue;

                        var read = await characteristic.ReadValueAsync(BluetoothCacheMode.Uncached).AsTask(timeout.Token);
                        Console.WriteLine("app_version_read uuid={0} status={1}", characteristic.Uuid, read.Status);
                        if (read.Status == GattCommunicationStatus.Success)
                            Console.WriteLine("app_version_hex={0} bytes={1}", BufferHex(read.Value), read.Value.Length);
                    }
                }
                if (displayOperation)
                    throw new InvalidOperationException("The EPD service was not found.");
            }
            finally
            {
                foreach (var service in discovery.Services)
                    service.Dispose();
            }
        }
    }

    public static ConcurrentQueue<BluetoothLEAdvertisementReceivedEventArgs> Capture(
        int seconds, bool stopOnConnectableMatch, string name, ulong address)
    {
        var packets = new ConcurrentQueue<BluetoothLEAdvertisementReceivedEventArgs>();
        var watcher = new BluetoothLEAdvertisementWatcher();
        watcher.ScanningMode = BluetoothLEScanningMode.Active;
        using (var stopped = new ManualResetEvent(false))
        using (var matched = new ManualResetEvent(false))
        {
            string error = null;
            Windows.Foundation.TypedEventHandler<BluetoothLEAdvertisementWatcher, BluetoothLEAdvertisementReceivedEventArgs>
                onReceived = (sender, packet) => {
                    packets.Enqueue(packet);
                    if (stopOnConnectableMatch && packet.IsConnectable &&
                        (address != 0 ? packet.BluetoothAddress == address :
                         string.Equals(packet.Advertisement.LocalName, name, StringComparison.OrdinalIgnoreCase)))
                        matched.Set();
                };
            Windows.Foundation.TypedEventHandler<BluetoothLEAdvertisementWatcher, BluetoothLEAdvertisementWatcherStoppedEventArgs>
                onStopped = (sender, detail) => {
                    error = detail.Error.ToString();
                    stopped.Set();
                };
            watcher.Received += onReceived;
            watcher.Stopped += onStopped;
            try
            {
                watcher.Start();
                int reason = WaitHandle.WaitAny(new WaitHandle[] { stopped, matched }, TimeSpan.FromSeconds(seconds));
                if (reason == 0 && error != "Success")
                    throw new InvalidOperationException("BLE watcher stopped: " + error);
                if (watcher.Status != BluetoothLEAdvertisementWatcherStatus.Started)
                    throw new InvalidOperationException("BLE watcher status: " + watcher.Status);
            }
            finally
            {
                watcher.Stop();
                stopped.WaitOne(TimeSpan.FromSeconds(1));
                watcher.Stopped -= onStopped;
                watcher.Received -= onReceived;
            }
        }
        return packets;
    }
}
'@
if (-not ('CalendarScan' -as [type])) {
    $compiler = Join-Path ([Runtime.InteropServices.RuntimeEnvironment]::GetRuntimeDirectory()) 'csc.exe'
    $build = Join-Path $env:TEMP ('calendar-winrt-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $build | Out-Null
    $sourcePath = Join-Path $build 'CalendarScan.cs'
    $assemblyPath = Join-Path $build 'CalendarScan.dll'
    try {
        Set-Content -LiteralPath $sourcePath -Value $source -Encoding UTF8
        $runtime = [System.WindowsRuntimeSystemExtensions].Assembly.Location
        $facade = [Reflection.Assembly]::Load('System.Runtime, Version=4.0.0.0, Culture=neutral, PublicKeyToken=b03f5f7f11d50a3a').Location
        $interop = [Reflection.Assembly]::Load('System.Runtime.InteropServices.WindowsRuntime, Version=4.0.0.0, Culture=neutral, PublicKeyToken=b03f5f7f11d50a3a').Location
        $displaySourcePath = Join-Path $PSScriptRoot 'CalendarDisplay.cs'
        $compilerOutput = & $compiler /nologo /target:library "/out:$assemblyPath" "/reference:$metadata" "/reference:$runtime" "/reference:$facade" "/reference:$interop" /reference:System.Drawing.dll $sourcePath $displaySourcePath
        if ($LASTEXITCODE -ne 0) { throw ($compilerOutput -join [Environment]::NewLine) }
        [Reflection.Assembly]::Load([IO.File]::ReadAllBytes($assemblyPath)) | Out-Null
    } finally {
        Remove-Item -LiteralPath $sourcePath, $assemblyPath -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $build -ErrorAction SilentlyContinue
    }
}

$planes = $null
if ($ImagePath) {
    $path = (Resolve-Path -LiteralPath $ImagePath).ProviderPath
    $planes = [CalendarDisplay]::EncodeImage($path)
    if ($ValidateImage) { return }
}

$connect = $Gatt -or $displayOperation
$addressValue = if ($Address) { [Convert]::ToUInt64(($Address -replace '[:-]'), 16) }
"scan_start=$(Get-Date -Format o) max_duration_seconds=$Seconds mode=Active name=$Name address=$Address"
$packets = @([CalendarScan]::Capture($Seconds, $connect, $Name, [uint64] $addressValue))
$devices = @($packets | Group-Object BluetoothAddress)
$matches = @($devices | Where-Object {
    if ($Address) {
        [uint64] $_.Name -eq $addressValue
    } elseif ($Name) {
        @($_.Group | Where-Object { $_.Advertisement.LocalName -eq $Name }).Count -gt 0
    } else {
        @($_.Group | Where-Object { $_.Advertisement.LocalName -like 'NRF_EPD_*' }).Count -gt 0
    }
})
foreach ($device in $matches) {
    foreach ($packet in $device.Group) {
        $advertisement = $packet.Advertisement
        [pscustomobject] @{
            timestamp = $packet.Timestamp.ToString('o')
            name = $advertisement.LocalName
            address = (([uint64] $packet.BluetoothAddress).ToString('X12') -replace '(..)(?!$)', '$1:')
            address_type = $packet.BluetoothAddressType.ToString()
            advertisement_type = $packet.AdvertisementType.ToString()
            rssi_dbm = $packet.RawSignalStrengthInDBm
            service_uuids = @($advertisement.ServiceUuids | ForEach-Object { $_.ToString() })
            data_sections = @($advertisement.DataSections | ForEach-Object {
                [pscustomobject] @{ type = ('0x{0:X2}' -f $_.DataType); hex = [CalendarScan]::SectionHex($_) }
            })
        } | ConvertTo-Json -Depth 4 -Compress
    }
}
"scan_end=$(Get-Date -Format o) packets_seen=$($packets.Count) devices_seen=$($devices.Count) matching_devices=$($matches.Count)"
if ($connect) {
    if ($matches.Count -ne 1) {
        throw 'GATT requires exactly one matching live device.'
    }
    $target = $matches[0].Group | Where-Object IsConnectable | Select-Object -Last 1
    if (-not $target) { throw 'No connectable advertisement was captured for the target.' }
    "gatt_start=$(Get-Date -Format o)"
    [CalendarScan]::Inspect($target.BluetoothAddress, $target.BluetoothAddressType, $displayOperation, $planes).GetAwaiter().GetResult() | Out-Null
    "gatt_end=$(Get-Date -Format o)"
}
