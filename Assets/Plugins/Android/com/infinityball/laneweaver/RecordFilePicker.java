package com.infinityball.laneweaver;

import android.app.Activity;
import android.content.Intent;

import com.unity3d.player.UnityPlayer;

import org.json.JSONObject;

public final class RecordFilePicker {
    public static void exportJson(String receiver, String callback, String json) {
        openPicker(receiver, callback, json, "export");
    }

    public static void importJson(String receiver, String callback) {
        openPicker(receiver, callback, "", "import");
    }

    private static void openPicker(String receiver, String callback, String json, String operation) {
        Activity activity = UnityPlayer.currentActivity;
        Intent intent = new Intent(activity, RecordFilePickerActivity.class);
        intent.putExtra("receiver", receiver);
        intent.putExtra("callback", callback);
        intent.putExtra("operation", operation);
        intent.putExtra("contents", json);
        activity.startActivity(intent);
    }

    static void sendResult(String receiver, String callback, String operation, String contents,
                           boolean success, boolean cancelled, String message) {
        try {
            JSONObject result = new JSONObject();
            result.put("operation", operation);
            result.put("contents", contents);
            result.put("success", success);
            result.put("cancelled", cancelled);
            result.put("message", message);
            UnityPlayer.UnitySendMessage(receiver, callback, result.toString());
        } catch (Exception exception) {
            UnityPlayer.UnitySendMessage(receiver, callback,
                    "{\"operation\":\"" + operation + "\",\"success\":false,\"message\":\"Could not prepare file picker result.\"}");
        }
    }
}
