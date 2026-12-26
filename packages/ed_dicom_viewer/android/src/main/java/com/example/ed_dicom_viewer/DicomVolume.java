package com.example.ed_dicom_viewer;

import com.imebra.CodecFactory;
import com.imebra.DataSet;
import com.imebra.Image;
import com.imebra.ReadingDataHandlerNumeric;
import java.io.File;
import java.io.FileOutputStream;
import java.io.RandomAccessFile;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.MappedByteBuffer;
import java.nio.channels.FileChannel;
import java.util.Arrays;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.function.BooleanSupplier;
import java.util.function.IntConsumer;

/** Temporary modality-value volume. Used only for regular, aligned stacks. */
final class DicomVolume implements AutoCloseable {
    final int width, height, depth;
    final float center, window;
    final boolean inverse;
    private final File file;
    private final RandomAccessFile access;
    private final MappedByteBuffer values;

    private DicomVolume(File file, int w, int h, int d, float center, float window,
                        boolean inverse) throws Exception {
        this.file = file; width = w; height = h; depth = d;
        this.center = center; this.window = window; this.inverse = inverse;
        access = new RandomAccessFile(file, "r");
        values = access.getChannel().map(FileChannel.MapMode.READ_ONLY, 0, file.length());
        values.order(ByteOrder.LITTLE_ENDIAN);
    }

    static DicomVolume prepare(File cache, List<String> paths, int sourceWidth, int sourceHeight,
                               int width, int height,
                               BooleanSupplier cancelled, IntConsumer progress) throws Exception {
        int depth = paths.size();
        long count = (long) width * height * depth;
        if (width < 2 || height < 2 || width > sourceWidth || height > sourceHeight ||
                (long) sourceWidth * sourceHeight > 16000000L || depth < 3 || count > 121_000_000L)
            throw new IllegalArgumentException("Unsupported volume size");
        long required = count * 4;
        if (cache.getUsableSpace() < required + 32L * 1024 * 1024)
            throw new IllegalStateException("Insufficient storage");
        File file = File.createTempFile("ghosn-mpr-", ".volume", cache);
        boolean success = false;
        try {
            int pixels = Math.multiplyExact(width, height);
            int sourcePixels = Math.multiplyExact(sourceWidth, sourceHeight);
            float[] samples = new float[(int) Math.min(1500000L, (count + 255) / 256 + depth)];
            int sampleCount = 0;
            boolean inverse = false;
            try (FileOutputStream output = new FileOutputStream(file); FileChannel channel = output.getChannel()) {
                ByteBuffer out = ByteBuffer.allocate(Math.multiplyExact(pixels, 4)).order(ByteOrder.LITTLE_ENDIAN);
                for (int z = 0; z < depth; z++) {
                    if (cancelled.getAsBoolean()) throw new IllegalStateException("Cancelled");
                    DataSet data = CodecFactory.load(paths.get(z));
                    Image image = data.getImageApplyModalityTransform(0);
                    try {
                        if (image.getWidth() != sourceWidth || image.getHeight() != sourceHeight || image.getChannelsNumber() != 1)
                            throw new IllegalArgumentException("Inconsistent image dimensions");
                        boolean inv = "MONOCHROME1".equals(image.getColorSpace());
                        if (z == 0) inverse = inv;
                        else if (inverse != inv) throw new IllegalArgumentException("Inconsistent photometric interpretation");
                        ReadingDataHandlerNumeric handler = image.getReadingDataHandler();
                        try {
                            int unit = (int) handler.getUnitSize();
                            if (handler.getSize() != sourcePixels || (unit != 1 && unit != 2 && unit != 4))
                                throw new IllegalArgumentException("Unsupported pixel layout");
                            byte[] raw = new byte[Math.multiplyExact(sourcePixels, unit)];
                            handler.data(raw);
                            ByteBuffer input = ByteBuffer.wrap(raw).order(ByteOrder.nativeOrder());
                            boolean signed = handler.isSigned(), floating = handler.isFloat();
                            out.clear();
                            for (int p = 0; p < pixels; p++) {
                                double sx = (p % width) * (sourceWidth - 1.0) / (width - 1);
                                double sy = (p / width) * (sourceHeight - 1.0) / (height - 1);
                                int x0 = (int) sx, y0 = (int) sy;
                                int x1 = Math.min(x0 + 1, sourceWidth - 1), y1 = Math.min(y0 + 1, sourceHeight - 1);
                                double fx = sx - x0, fy = sy - y0;
                                float value = (float) ((1 - fy) * ((1 - fx) * sample(input, y0 * sourceWidth + x0, unit, signed, floating)
                                        + fx * sample(input, y0 * sourceWidth + x1, unit, signed, floating))
                                        + fy * ((1 - fx) * sample(input, y1 * sourceWidth + x0, unit, signed, floating)
                                        + fx * sample(input, y1 * sourceWidth + x1, unit, signed, floating)));
                                if (!Float.isFinite(value)) throw new IllegalArgumentException("Invalid pixel value");
                                out.putFloat(value);
                                if ((p % 256 == 0) && sampleCount < samples.length) samples[sampleCount++] = value;
                            }
                            out.flip();
                            while (out.hasRemaining()) channel.write(out);
                        } finally { handler.delete(); }
                    } finally { image.delete(); data.delete(); }
                    progress.accept(z + 1);
                }
            }
            if (sampleCount == 0) throw new IllegalStateException("Empty volume");
            Arrays.sort(samples, 0, sampleCount);
            float low = samples[(int) ((sampleCount - 1) * .01)];
            float high = samples[(int) ((sampleCount - 1) * .99)];
            DicomVolume volume = new DicomVolume(file, width, height, depth,
                    (low + high) / 2, Math.max(1, high - low), inverse);
            success = true;
            return volume;
        } finally { if (!success) file.delete(); }
    }

    private static float sample(ByteBuffer input, int index, int unit, boolean signed, boolean floating) {
        int offset = index * unit;
        if (floating && unit == 4) return input.getFloat(offset);
        if (unit == 1) { byte b = input.get(offset); return signed ? b : b & 255; }
        if (unit == 2) { short s = input.getShort(offset); return signed ? s : s & 65535; }
        int n = input.getInt(offset);
        return signed ? n : (float) (n & 0xffffffffL);
    }

    Map<String, Object> render(int plane, int index, double level, double windowWidth) {
        int w, h, limit;
        if (plane == 0) { w = width; h = height; limit = depth; }
        else if (plane == 1) { w = width; h = depth; limit = height; }
        else if (plane == 2) { w = height; h = depth; limit = width; }
        else throw new IllegalArgumentException("Unknown plane");
        if (index < 0 || index >= limit || !Double.isFinite(level) ||
                !Double.isFinite(windowWidth) || windowWidth <= 0) throw new IllegalArgumentException("Invalid view");
        byte[] rgba = new byte[Math.multiplyExact(Math.multiplyExact(w, h), 4)];
        int out = 0;
        double min = level - windowWidth / 2;
        for (int v = 0; v < h; v++) {
            for (int u = 0; u < w; u++) {
                int x = plane == 2 ? index : u;
                int y = plane == 0 ? v : plane == 1 ? index : u;
                int z = plane == 0 ? index : depth - 1 - v;
                int offset = (z * height * width + y * width + x) * 4;
                double normalized = (values.getFloat(offset) - min) / windowWidth;
                int gray = (int) Math.round(Math.max(0, Math.min(1, normalized)) * 255);
                if (inverse) gray = 255 - gray;
                rgba[out++] = (byte) gray; rgba[out++] = (byte) gray;
                rgba[out++] = (byte) gray; rgba[out++] = (byte) 255;
            }
        }
        Map<String, Object> frame = new HashMap<>();
        frame.put("width", w); frame.put("height", h); frame.put("rgba", rgba);
        return frame;
    }

    @Override public void close() throws Exception { access.close(); file.delete(); }
}
