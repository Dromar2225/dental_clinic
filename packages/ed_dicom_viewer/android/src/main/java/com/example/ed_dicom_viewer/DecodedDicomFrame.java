package com.example.ed_dicom_viewer;

public final class DecodedDicomFrame {
    public final int width;
    public final int height;
    public final byte[] rgba;

    DecodedDicomFrame(int width, int height, byte[] rgba) {
        this.width = width;
        this.height = height;
        this.rgba = rgba;
    }
}
