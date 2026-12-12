package com.infinityball.laneweaver;

import android.app.Activity;
import android.content.Intent;
import android.net.Uri;
import android.os.Bundle;

import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.nio.charset.StandardCharsets;

public final class RecordFilePickerActivity extends Activity {
    private static final int REQUEST_PICK = 7134;
    private String receiver;
    private String callback;
    private String operation;
    private String contents;

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        receiver = getIntent().getStringExtra("receiver");
        callback = getIntent().getStringExtra("callback");
        operation = getIntent().getStringExtra("operation");
        contents = getIntent().getStringExtra("contents");

        Intent picker;
        if ("export".equals(operation)) {
            picker = new Intent(Intent.ACTION_CREATE_DOCUMENT);
            picker.putExtra(Intent.EXTRA_TITLE, "lane-weaver-records.json");
        } else {
            picker = new Intent(Intent.ACTION_OPEN_DOCUMENT);
        }
        picker.addCategory(Intent.CATEGORY_OPENABLE);
        picker.setType("application/json");
        startActivityForResult(picker, REQUEST_PICK);
    }

    @Override
    protected void onActivityResult(int requestCode, int resultCode, Intent data) {
        super.onActivityResult(requestCode, resultCode, data);
        if (requestCode != REQUEST_PICK) return;
        if (resultCode != RESULT_OK || data == null || data.getData() == null) {
            RecordFilePicker.sendResult(receiver, callback, operation, "", false, true, "File selection cancelled.");
            finish();
            return;
        }

        try {
            Uri uri = data.getData();
            if ("export".equals(operation)) {
                OutputStream stream = getContentResolver().openOutputStream(uri, "wt");
                if (stream == null) throw new IllegalStateException("Could not open the selected file.");
                try {
                    stream.write(contents.getBytes(StandardCharsets.UTF_8));
                } finally {
                    stream.close();
                }
                RecordFilePicker.sendResult(receiver, callback, operation, "", true, false, "Records exported.");
            } else {
                InputStream stream = getContentResolver().openInputStream(uri);
                if (stream == null) throw new IllegalStateException("Could not open the selected file.");
                ByteArrayOutputStream buffer = new ByteArrayOutputStream();
                try {
                    byte[] chunk = new byte[4096];
                    int count;
                    while ((count = stream.read(chunk)) != -1) {
                        if (buffer.size() + count > 1024 * 1024)
                            throw new IllegalArgumentException("Record file exceeds the 1 MB size limit.");
                        buffer.write(chunk, 0, count);
                    }
                } finally {
                    stream.close();
                }
                RecordFilePicker.sendResult(receiver, callback, operation,
                        new String(buffer.toByteArray(), StandardCharsets.UTF_8), true, false, "Record file selected.");
            }
        } catch (Exception exception) {
            RecordFilePicker.sendResult(receiver, callback, operation, "", false, false, exception.getMessage());
        }
        finish();
    }
}
