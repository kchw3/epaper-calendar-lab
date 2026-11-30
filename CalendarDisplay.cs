using System;
using System.Drawing;
using System.Threading;
using System.Threading.Tasks;
using Windows.Devices.Bluetooth;
using Windows.Devices.Bluetooth.GenericAttributeProfile;
using Windows.Storage.Streams;

public static class CalendarDisplay
{
    internal static readonly Guid AppVersion = new Guid("62750003-d828-918d-fb46-b6c11c675aec");
    private static readonly Guid Command = new Guid("62750002-d828-918d-fb46-b6c11c675aec");

    private const int Width = 400;
    private const int Height = 300;
    private const int RowBytes = Width / 8;

    public static byte[][] EncodeImage(string path)
    {
        using (var image = new Bitmap(path))
        {
            if (image.Width != Width || image.Height != Height)
                throw new ArgumentException("Image must be exactly 400 x 300 pixels.");

            var black = new byte[RowBytes * Height];
            var red = new byte[RowBytes * Height];
            int whitePixels = 0;
            int blackPixels = 0;
            int redPixels = 0;
            for (int y = 0; y < Height; y++)
            {
                for (int x = 0; x < Width; x++)
                {
                    var pixel = image.GetPixel(x, y).ToArgb();
                    var index = y * RowBytes + x / 8;
                    var bit = (byte)(0x80 >> (x % 8));
                    if (pixel == Color.White.ToArgb())
                        whitePixels++;
                    else if (pixel == Color.Black.ToArgb())
                        blackPixels++;
                    else if (pixel == Color.Red.ToArgb())
                        redPixels++;
                    else
                        throw new ArgumentException("Use only opaque white, black, and red. Invalid pixel at " + x + "," + y + ".");

                    if (pixel != Color.Black.ToArgb())
                        black[index] |= bit;
                    if (pixel != Color.Red.ToArgb())
                        red[index] |= bit;
                }
            }
            Console.WriteLine("image_validated=400x300 white_pixels={0} black_pixels={1} red_pixels={2} bytes_per_plane={3}",
                whitePixels, blackPixels, redPixels, black.Length);
            return new[] { black, red };
        }
    }

    internal static async Task Run(GattDeviceService service, byte[][] planes, CancellationToken timeout)
    {
        var discovered = await service.GetCharacteristicsAsync(BluetoothCacheMode.Uncached).AsTask(timeout);
        RequireSuccess(discovered.Status, "EPD characteristic discovery");

        GattCharacteristic command = null;
        GattCharacteristic version = null;
        foreach (var characteristic in discovered.Characteristics)
        {
            if (characteristic.Uuid == Command &&
                (characteristic.CharacteristicProperties & GattCharacteristicProperties.Write) != 0)
                command = characteristic;
            if (characteristic.Uuid == AppVersion &&
                (characteristic.CharacteristicProperties & GattCharacteristicProperties.Read) != 0)
                version = characteristic;
        }
        if (command == null || version == null)
            throw new InvalidOperationException("The device does not expose the expected EPD characteristics.");

        var read = await version.ReadValueAsync(BluetoothCacheMode.Uncached).AsTask(timeout);
        RequireSuccess(read.Status, "App Version read");
        var versionBytes = ReadBytes(read.Value);
        if (versionBytes.Length != 1 || versionBytes[0] != 0x19)
            throw new InvalidOperationException("Display operations require EPD App Version 0x19.");

        if (planes == null)
        {
            await RestoreCalendar(command, timeout);
            return;
        }

        await CheckProfile(command, timeout);
        int chunkBytes = Math.Min(242, (int)service.Session.MaxPduSize - 5);
        if (chunkBytes < 18)
            throw new InvalidOperationException("The negotiated ATT MTU is too small.");
        Console.WriteLine("image_chunk_bytes=" + chunkBytes);

        await Write(command, new byte[] { 0x01 }, "initialize saved profile", timeout);
        await WritePlane(command, planes[0], 0x0F, "black", chunkBytes, timeout);
        await WritePlane(command, planes[1], 0x00, "red", chunkBytes, timeout);
        await Write(command, new byte[] { 0x05 }, "full display refresh", timeout);
        Console.WriteLine("image_refresh_status=Success");
        await Task.Delay(TimeSpan.FromSeconds(30));
    }

    private static async Task CheckProfile(GattCharacteristic command, CancellationToken timeout)
    {
        if ((command.CharacteristicProperties & GattCharacteristicProperties.Notify) == 0)
            throw new InvalidOperationException("The EPD characteristic does not support profile notifications.");

        var notification = new TaskCompletionSource<byte[]>(TaskCreationOptions.RunContinuationsAsynchronously);
        Windows.Foundation.TypedEventHandler<GattCharacteristic, GattValueChangedEventArgs> onValue =
            (sender, args) => {
                try { notification.TrySetResult(ReadBytes(args.CharacteristicValue)); }
                catch (Exception error) { notification.TrySetException(error); }
            };
        command.ValueChanged += onValue;
        try
        {
            var status = await command.WriteClientCharacteristicConfigurationDescriptorAsync(
                GattClientCharacteristicConfigurationDescriptorValue.Notify).AsTask(timeout);
            RequireSuccess(status, "profile notification subscription");
            if (await Task.WhenAny(notification.Task, Task.Delay(TimeSpan.FromSeconds(8), timeout)) != notification.Task)
                throw new TimeoutException("No saved profile notification arrived.");
            var profile = await notification.Task;
            if (profile.Length != 13 || profile[7] != 0x02)
                throw new InvalidOperationException("Image transfer requires saved profile 0x02 (400 x 300 SSD1619 BWR).");
            Console.WriteLine("saved_profile=0x02");
        }
        finally
        {
            command.ValueChanged -= onValue;
        }
    }

    private static async Task WritePlane(GattCharacteristic characteristic, byte[] plane, byte flag,
        string name, int chunkBytes, CancellationToken timeout)
    {
        for (int offset = 0; offset < plane.Length; offset += chunkBytes)
        {
            int size = Math.Min(chunkBytes, plane.Length - offset);
            var packet = new byte[size + 2];
            packet[0] = 0x30;
            packet[1] = (byte)(flag | (offset == 0 ? 0x00 : 0xF0));
            System.Buffer.BlockCopy(plane, offset, packet, 2, size);
            await Write(characteristic, packet, name + " plane at byte " + offset, timeout);
        }
        Console.WriteLine("image_plane_complete={0} bytes={1}", name, plane.Length);
    }

    private static async Task RestoreCalendar(GattCharacteristic command, CancellationToken timeout)
    {
        var now = DateTimeOffset.Now;
        long time = now.ToUnixTimeSeconds();
        if (time < 0 || time > UInt32.MaxValue || now.Offset.Minutes != 0)
            throw new InvalidOperationException("EPD v1.9 requires a 32-bit timestamp and a whole-hour UTC offset.");

        var packet = new byte[] {
            0x20, (byte)(time >> 24), (byte)(time >> 16), (byte)(time >> 8), (byte)time,
            unchecked((byte)(sbyte)now.Offset.TotalHours)
        };
        await Write(command, packet, "calendar time sync", timeout);
        Console.WriteLine("calendar_sync_status=Success local_time={0:o}", now);
        await Task.Delay(TimeSpan.FromSeconds(30));
    }

    private static async Task Write(GattCharacteristic characteristic, byte[] packet,
        string operation, CancellationToken timeout)
    {
        using (var writer = new DataWriter())
        {
            writer.WriteBytes(packet);
            var status = await characteristic.WriteValueAsync(
                writer.DetachBuffer(), GattWriteOption.WriteWithResponse).AsTask(timeout);
            RequireSuccess(status, operation);
        }
    }

    private static void RequireSuccess(GattCommunicationStatus status, string operation)
    {
        if (status != GattCommunicationStatus.Success)
            throw new InvalidOperationException(operation + " failed: " + status);
    }

    private static byte[] ReadBytes(IBuffer buffer)
    {
        using (var reader = DataReader.FromBuffer(buffer))
        {
            var bytes = new byte[buffer.Length];
            reader.ReadBytes(bytes);
            return bytes;
        }
    }
}
