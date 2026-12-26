package com.example.ed_dicom_viewer;

import android.os.Handler;
import android.os.Looper;
import androidx.annotation.NonNull;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.HashMap;
import java.util.Map;
import java.util.List;
import java.util.Set;
import java.util.concurrent.ConcurrentHashMap;
import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

public class EdDicomViewerPlugin implements FlutterPlugin, MethodChannel.MethodCallHandler {
    private MethodChannel channel;
    private ExecutorService decoder;
    private ExecutorService volumeWorker;
    private ExecutorService previewWorker;
    private ExecutorService previewReader;
    private final Map<String, java.util.concurrent.atomic.AtomicBoolean> previewSessions = new ConcurrentHashMap<>();
    private final Map<String, java.util.concurrent.atomic.AtomicInteger> previewTargets = new ConcurrentHashMap<>();
    private final Map<String, DicomVolume> volumes = new HashMap<>();
    // Keep the most recently prepared volume for reopening during this app session.
    private DicomVolume cachedVolume;
    private String cachedVolumeKey;
    private File cacheDir;
    private final Set<String> cancelled = ConcurrentHashMap.newKeySet();
    private final Map<String, java.util.concurrent.atomic.AtomicInteger> progress = new ConcurrentHashMap<>();
    private final Handler main = new Handler(Looper.getMainLooper());

    @Override
    public void onAttachedToEngine(@NonNull FlutterPluginBinding binding) {
        System.loadLibrary("imebra_lib");
        decoder = Executors.newSingleThreadExecutor();
        volumeWorker = Executors.newSingleThreadExecutor();
        previewWorker = Executors.newSingleThreadExecutor();
        previewReader = Executors.newSingleThreadExecutor();
        cacheDir = binding.getApplicationContext().getCacheDir();
        File[] stale = cacheDir.listFiles((dir, name) -> name.startsWith("ghosn-mpr-") && name.endsWith(".volume"));
        if (stale != null) for (File file : stale) file.delete();
        channel = new MethodChannel(binding.getBinaryMessenger(), "ed_dicom_viewer");
        channel.setMethodCallHandler(this);
    }

    @Override
    public void onMethodCall(@NonNull MethodCall call, @NonNull MethodChannel.Result result) {
        if (call.method.equals("startPreviews") || call.method.equals("readPreview") || call.method.equals("stopPreviews")) {
            String id = call.argument("id");
            if (id == null || !id.matches("[a-zA-Z0-9-]{1,64}")) {
                result.error("INVALID_SESSION", "Invalid preview session", null); return;
            }
            File folder = new File(cacheDir, "ghosn-preview-" + id);
            if (call.method.equals("readPreview")) {
                int index = ((Number) call.argument("index")).intValue();
                java.util.concurrent.atomic.AtomicInteger target = previewTargets.get(id);
                if (target != null) target.set(index);
                previewReader.execute(() -> {
                    byte[] bytes = null;
                    try { if (index >= 0) bytes = read(new File(folder, index + ".jpg")); }
                    catch (IOException ignored) { }
                    byte[] value = bytes;
                    main.post(() -> result.success(value));
                });
            } else if (call.method.equals("stopPreviews")) {
                java.util.concurrent.atomic.AtomicBoolean stop = previewSessions.remove(id);
                previewTargets.remove(id);
                if (stop != null) stop.set(true);
                previewWorker.execute(() -> { File[] files = folder.listFiles();
                    if (files != null) for (File file : files) file.delete(); folder.delete(); });
                result.success(null);
            } else {
                List<String> paths = call.argument("paths");
                java.util.concurrent.atomic.AtomicBoolean stop = new java.util.concurrent.atomic.AtomicBoolean();
                previewSessions.put(id, stop);
                java.util.concurrent.atomic.AtomicInteger target = new java.util.concurrent.atomic.AtomicInteger();
                previewTargets.put(id, target);
                previewWorker.execute(() -> {
                    android.os.Process.setThreadPriority(android.os.Process.THREAD_PRIORITY_BACKGROUND);
                    if (!folder.mkdirs() && !folder.isDirectory()) return;
                    boolean[] done = new boolean[paths.size()];
                    int cursor = 0;
                    for (int completed = 0; completed < paths.size() && !stop.get(); completed++) {
                        int i = -1, center = Math.max(0, Math.min(paths.size() - 1, target.get()));
                        for (int distance = 0; distance <= 12 && i < 0; distance++) {
                            int forward = center + distance, backward = center - distance;
                            if (forward < done.length && !done[forward]) i = forward;
                            else if (backward >= 0 && !done[backward]) i = backward;
                        }
                        if (i < 0) {
                            while (cursor < done.length && done[cursor]) cursor++;
                            if (cursor >= done.length) break;
                            i = cursor;
                        }
                        done[i] = true;
                        android.graphics.Bitmap full = null, small = null;
                        File partial = new File(folder, i + ".tmp");
                        try {
                            DecodedDicomFrame frame = new EdDicomManager().readDicomFile(paths.get(i));
                            full = android.graphics.Bitmap.createBitmap(frame.width, frame.height, android.graphics.Bitmap.Config.ARGB_8888);
                            full.copyPixelsFromBuffer(java.nio.ByteBuffer.wrap(frame.rgba));
                            float scale = Math.min(1f, 384f / Math.max(frame.width, frame.height));
                            small = android.graphics.Bitmap.createScaledBitmap(full, Math.max(1, Math.round(frame.width * scale)),
                                    Math.max(1, Math.round(frame.height * scale)), true);
                            try (FileOutputStream output = new FileOutputStream(partial)) {
                                if (!small.compress(android.graphics.Bitmap.CompressFormat.JPEG, 85, output)) continue;
                            }
                            if (!stop.get()) partial.renameTo(new File(folder, i + ".jpg"));
                        } catch (Exception | LinkageError ignored) {
                            // A failed preview does not prevent full-resolution viewing.
                        } finally {
                            partial.delete();
                            if (small != null && small != full) small.recycle();
                            if (full != null) full.recycle();
                        }
                    }
                });
                result.success(null);
            }
            return;
        }
        if (call.method.equals("volumeProgress")) {
            java.util.concurrent.atomic.AtomicInteger value = progress.get((String) call.argument("id"));
            result.success(value == null ? 0 : value.get());
            return;
        }
        if (call.method.equals("prepareVolume") || call.method.equals("renderVolume") ||
                call.method.equals("closeVolume")) {
            if (call.method.equals("closeVolume")) cancelled.add((String) call.argument("id"));
            volumeWorker.execute(() -> {
                try {
                    String id = call.argument("id");
                    Object response;
                    if (call.method.equals("prepareVolume")) {
                        List<String> paths = call.argument("paths");
                        int width = ((Number) call.argument("width")).intValue();
                        int height = ((Number) call.argument("height")).intValue();
                        int outputWidth = ((Number) call.argument("outputWidth")).intValue();
                        int outputHeight = ((Number) call.argument("outputHeight")).intValue();
                        DicomVolume old = volumes.remove(id);
                        if (old != null && old != cachedVolume && !volumes.containsValue(old)) old.close();
                        String key = volumeKey(paths, width, height, outputWidth, outputHeight);
                        java.util.concurrent.atomic.AtomicInteger completed = new java.util.concurrent.atomic.AtomicInteger();
                        progress.put(id, completed);
                        DicomVolume volume;
                        try {
                            if (cancelled.contains(id)) throw new IllegalStateException("Cancelled");
                            if (key.equals(cachedVolumeKey) && cachedVolume != null) {
                                volume = cachedVolume;
                            } else {
                                volume = DicomVolume.prepare(cacheDir, paths, width, height, outputWidth, outputHeight,
                                        () -> cancelled.contains(id), completed::set);
                                DicomVolume previous = cachedVolume;
                                cachedVolume = volume;
                                cachedVolumeKey = key;
                                if (previous != null && !volumes.containsValue(previous)) previous.close();
                            }
                        } finally { progress.remove(id); }
                        volumes.put(id, volume);
                        Map<String, Object> info = new HashMap<>();
                        info.put("center", (double) volume.center);
                        info.put("window", (double) volume.window);
                        response = info;
                    } else if (call.method.equals("renderVolume")) {
                        DicomVolume volume = volumes.get(id);
                        if (volume == null) throw new IllegalStateException("Volume unavailable");
                        response = volume.render(((Number) call.argument("plane")).intValue(),
                                ((Number) call.argument("index")).intValue(),
                                ((Number) call.argument("center")).doubleValue(),
                                ((Number) call.argument("window")).doubleValue());
                    } else {
                        DicomVolume volume = volumes.remove(id);
                        if (volume != null && volume != cachedVolume && !volumes.containsValue(volume)) volume.close();
                        cancelled.remove(id);
                        response = null;
                    }
                    Object value = response;
                    main.post(() -> result.success(value));
                } catch (Exception | LinkageError error) {
                    android.util.Log.w("GhosnMpr", "Volume operation failed: " +
                            error.getClass().getSimpleName() + " / " + safeVolumeReason(error));
                    String reason = safeVolumeReason(error);
                    main.post(() -> result.error("VOLUME_FAILED", "Unable to prepare or render volume", reason));
                }
            });
            return;
        }
        if (!call.method.equals("getViewDicom")) {
            result.notImplemented();
            return;
        }
        String path = call.argument("filePath");
        if (path == null || decoder == null) {
            result.error("INVALID_FILE", "No file selected", null);
            return;
        }
        decoder.execute(() -> {
            try {
                DecodedDicomFrame image = new EdDicomManager().readDicomFile(path);
                if (image == null || image.rgba == null || image.rgba.length == 0) {
                    main.post(() -> result.error("DECODE_FAILED", "Unable to decode image", null));
                } else {
                    // StandardMessageCodec transfers byte arrays directly.
                    Map<String, Object> frame = new HashMap<>();
                    frame.put("width", image.width);
                    frame.put("height", image.height);
                    frame.put("rgba", image.rgba);
                    main.post(() -> result.success(frame));
                }
            } catch (Exception | LinkageError error) {
                main.post(() -> result.error("DECODE_FAILED", "Unable to decode image", null));
            }
        });
    }

    // Never log file paths, patient identifiers, or native exception messages.
    private static String safeVolumeReason(Throwable error) {
        String message = error.getMessage();
        if (message == null) return "unspecified";
        for (String reason : new String[]{"Unsupported volume size", "Insufficient storage",
                "Inconsistent image dimensions", "Inconsistent photometric interpretation",
                "Unsupported pixel layout", "Invalid pixel value", "Empty volume", "Cancelled",
                "Volume unavailable", "Unknown plane", "Invalid view"}) {
            if (message.equals(reason)) return reason;
        }
        return "native-or-file-error";
    }

    private static String volumeKey(List<String> paths, int width, int height, int outWidth, int outHeight) throws Exception {
        java.security.MessageDigest digest = java.security.MessageDigest.getInstance("SHA-256");
        digest.update((width + ":" + height + ":" + outWidth + ":" + outHeight).getBytes(java.nio.charset.StandardCharsets.UTF_8));
        for (String path : paths) {
            File file = new File(path);
            digest.update(("\n" + path + ":" + file.length() + ":" + file.lastModified()).getBytes(java.nio.charset.StandardCharsets.UTF_8));
        }
        return java.util.Base64.getEncoder().encodeToString(digest.digest());
    }

    private byte[] read(File file) throws IOException {
        try (InputStream input = new FileInputStream(file);
             ByteArrayOutputStream output = new ByteArrayOutputStream()) {
            byte[] buffer = new byte[16384];
            int count;
            while ((count = input.read(buffer)) != -1) output.write(buffer, 0, count);
            return output.toByteArray();
        }
    }

    @Override
    public void onDetachedFromEngine(@NonNull FlutterPluginBinding binding) {
        channel.setMethodCallHandler(null);
        decoder.shutdown();
        decoder = null;
        volumeWorker.execute(() -> {
            Set<DicomVolume> all = new java.util.HashSet<>(volumes.values());
            if (cachedVolume != null) all.add(cachedVolume);
            for (DicomVolume volume : all) {
                try { volume.close(); } catch (Exception ignored) { }
            }
            volumes.clear();
            cachedVolume = null;
            cachedVolumeKey = null;
        });
        volumeWorker.shutdown();
        for (java.util.concurrent.atomic.AtomicBoolean stop : previewSessions.values()) stop.set(true);
        previewWorker.shutdown();
        previewReader.shutdown();
    }
}
