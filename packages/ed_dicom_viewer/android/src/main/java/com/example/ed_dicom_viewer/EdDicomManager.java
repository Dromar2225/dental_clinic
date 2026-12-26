package com.example.ed_dicom_viewer;

import com.imebra.CodecFactory;
import com.imebra.ColorTransformsFactory;
import com.imebra.DataSet;
import com.imebra.DrawBitmap;
import com.imebra.Image;
import com.imebra.Memory;
import com.imebra.PipeStream;
import com.imebra.StreamReader;
import com.imebra.TransformsChain;
import com.imebra.VOILUT;
import com.imebra.drawBitmapType_t;
import java.io.ByteArrayInputStream;

public class EdDicomManager {
    DecodedDicomFrame readDicomFile(String path) {
        CodecFactory.setMaximumImageSize(8192, 8192);
        DataSet data = CodecFactory.load(path);
        try {
            Image image = data.getImageApplyModalityTransform(0);
            try {
                int width = (int) image.getWidth(), height = (int) image.getHeight();
                if (width <= 0 || height <= 0 || (long) width * height > 16000000L)
                    throw new IllegalArgumentException("Unsupported image dimensions");
                TransformsChain chain = new TransformsChain();
                try {
                    if (ColorTransformsFactory.isMonochrome(image.getColorSpace()))
                        chain.addTransform(new VOILUT(VOILUT.getOptimalVOI(image, 0, 0, width, height)));
                    DrawBitmap draw = new DrawBitmap(chain);
                    try {
                        Memory memory = draw.getBitmap(image, drawBitmapType_t.drawBitmapRGBA, 4);
                        try {
                            byte[] rgba = new byte[(int) memory.size()];
                            memory.data(rgba);
                            if (rgba.length != (long) width * height * 4)
                                throw new IllegalStateException("Unexpected frame size");
                            return new DecodedDicomFrame(width, height, rgba);
                        } finally { memory.delete(); }
                    } finally { draw.delete(); }
                } finally { chain.delete(); }
            } finally { image.delete(); }
        } finally { data.delete(); }
    }

    DecodedDicomFrame readDicomFile(byte[] fileBytes) {
        CodecFactory.setMaximumImageSize(8192, 8192);
        PipeStream pipe = new PipeStream(32000);
        Thread writer = new Thread(new ImebraPipeStream(pipe, new ByteArrayInputStream(fileBytes)));
        writer.start();
        DataSet data = CodecFactory.load(new StreamReader(pipe.getStreamInput()));
        Image image = data.getImageApplyModalityTransform(0);
        int width = (int) image.getWidth();
        int height = (int) image.getHeight();
        if (width <= 0 || height <= 0 || width > 8192 || height > 8192 ||
                (long) width * height > 16000000L) {
            throw new IllegalArgumentException("Unsupported image dimensions");
        }
        TransformsChain chain = new TransformsChain();
        if (ColorTransformsFactory.isMonochrome(image.getColorSpace())) {
            chain.addTransform(new VOILUT(VOILUT.getOptimalVOI(image, 0, 0, width, height)));
        }
        Memory memory = new DrawBitmap(chain).getBitmap(image, drawBitmapType_t.drawBitmapRGBA, 4);
        byte[] rgba = new byte[(int) memory.size()];
        memory.data(rgba);
        if (rgba.length != (long) width * height * 4) {
            throw new IllegalStateException("Unexpected frame size");
        }
        return new DecodedDicomFrame(width, height, rgba);
    }
}
