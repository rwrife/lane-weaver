using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using UnityEngine;

namespace Weaver.Persistence
{
    [Serializable]
    public sealed class RecordPickerResponse
    {
        public string operation;
        public string contents;
        public string message;
        public bool success;
        public bool cancelled;
    }

    public sealed class RecordFilePickerReceiver : MonoBehaviour
    {
        public Action<RecordPickerResponse> Completed;

        public void OnRecordPickerComplete(string json)
        {
            RecordPickerResponse response = JsonUtility.FromJson<RecordPickerResponse>(json);
            Completed?.Invoke(response);
        }
    }

    public static class RecordFilePicker
    {
#if UNITY_STANDALONE_WIN && !UNITY_EDITOR
        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        private struct OpenFileName
        {
            public int size;
            public IntPtr owner;
            public IntPtr instance;
            [MarshalAs(UnmanagedType.LPWStr)] public string filter;
            [MarshalAs(UnmanagedType.LPWStr)] public string customFilter;
            public int maxCustomFilter;
            public int filterIndex;
            [MarshalAs(UnmanagedType.LPWStr)] public StringBuilder file;
            public int maxFile;
            [MarshalAs(UnmanagedType.LPWStr)] public StringBuilder fileTitle;
            public int maxFileTitle;
            [MarshalAs(UnmanagedType.LPWStr)] public string initialDirectory;
            [MarshalAs(UnmanagedType.LPWStr)] public string title;
            public int flags;
            public short fileOffset;
            public short fileExtension;
            [MarshalAs(UnmanagedType.LPWStr)] public string defaultExtension;
            public IntPtr customData;
            public IntPtr hook;
            [MarshalAs(UnmanagedType.LPWStr)] public string templateName;
            public IntPtr reserved;
            public int reservedValue;
            public int flagsEx;
        }

        [DllImport("comdlg32.dll", EntryPoint = "GetSaveFileNameW", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern bool GetSaveFileName(ref OpenFileName fileName);

        [DllImport("comdlg32.dll", EntryPoint = "GetOpenFileNameW", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern bool GetOpenFileName(ref OpenFileName fileName);
#elif UNITY_IOS && !UNITY_EDITOR
        [DllImport("__Internal")]
        private static extern void LaneWeaverExportJson(string json, string receiver, string callback);

        [DllImport("__Internal")]
        private static extern void LaneWeaverImportJson(string receiver, string callback);
#elif UNITY_ANDROID && !UNITY_EDITOR
        private const string AndroidPickerClass = "com.infinityball.laneweaver.RecordFilePicker";
#endif

        public static void Export(string json, RecordFilePickerReceiver receiver)
        {
#if UNITY_STANDALONE_WIN && !UNITY_EDITOR
            OpenFileName dialog = CreateDialog("Export Lane Weaver records", "json", 0x00000002 | 0x00000800 | 0x00080000);
            if (!GetSaveFileName(ref dialog))
            {
                receiver.OnRecordPickerComplete(Result("export", cancelled: true, message: "Export cancelled."));
                return;
            }

            try
            {
                File.WriteAllText(dialog.file.ToString(), json, new UTF8Encoding(false));
                receiver.OnRecordPickerComplete(Result("export", success: true, message: "Records exported."));
            }
            catch (IOException exception)
            {
                receiver.OnRecordPickerComplete(Result("export", message: exception.Message));
            }
            catch (UnauthorizedAccessException exception)
            {
                receiver.OnRecordPickerComplete(Result("export", message: exception.Message));
            }
#elif UNITY_ANDROID && !UNITY_EDITOR
            using (AndroidJavaClass picker = new AndroidJavaClass(AndroidPickerClass))
                picker.CallStatic("exportJson", receiver.gameObject.name, nameof(RecordFilePickerReceiver.OnRecordPickerComplete), json);
#elif UNITY_IOS && !UNITY_EDITOR
            LaneWeaverExportJson(json, receiver.gameObject.name, nameof(RecordFilePickerReceiver.OnRecordPickerComplete));
#else
            receiver.OnRecordPickerComplete(Result("export", message: "File export is available in Windows, Android, and iOS builds."));
#endif
        }

        public static void Import(RecordFilePickerReceiver receiver)
        {
#if UNITY_STANDALONE_WIN && !UNITY_EDITOR
            OpenFileName dialog = CreateDialog("Restore Lane Weaver records", "json", 0x00000008 | 0x00000800 | 0x00001000 | 0x00080000);
            if (!GetOpenFileName(ref dialog))
            {
                receiver.OnRecordPickerComplete(Result("import", cancelled: true, message: "Restore cancelled."));
                return;
            }

            try
            {
                string path = dialog.file.ToString();
                if (new FileInfo(path).Length > 1024 * 1024)
                    throw new InvalidDataException("Record file exceeds the 1 MB size limit.");
                string contents = File.ReadAllText(path, Encoding.UTF8);
                receiver.OnRecordPickerComplete(Result("import", contents: contents, success: true, message: "Record file selected."));
            }
            catch (InvalidDataException exception)
            {
                receiver.OnRecordPickerComplete(Result("import", message: exception.Message));
            }
            catch (IOException exception)
            {
                receiver.OnRecordPickerComplete(Result("import", message: exception.Message));
            }
            catch (UnauthorizedAccessException exception)
            {
                receiver.OnRecordPickerComplete(Result("import", message: exception.Message));
            }
#elif UNITY_ANDROID && !UNITY_EDITOR
            using (AndroidJavaClass picker = new AndroidJavaClass(AndroidPickerClass))
                picker.CallStatic("importJson", receiver.gameObject.name, nameof(RecordFilePickerReceiver.OnRecordPickerComplete));
#elif UNITY_IOS && !UNITY_EDITOR
            LaneWeaverImportJson(receiver.gameObject.name, nameof(RecordFilePickerReceiver.OnRecordPickerComplete));
#else
            receiver.OnRecordPickerComplete(Result("import", message: "File restore is available in Windows, Android, and iOS builds."));
#endif
        }

#if UNITY_STANDALONE_WIN && !UNITY_EDITOR
        private static OpenFileName CreateDialog(string title, string extension, int flags)
        {
            var file = new StringBuilder(32768);
            var fileTitle = new StringBuilder(512);
            return new OpenFileName
            {
                size = Marshal.SizeOf<OpenFileName>(),
                filter = "JSON record files\0*.json\0All files\0*.*\0\0",
                filterIndex = 1,
                file = file,
                maxFile = file.Capacity,
                fileTitle = fileTitle,
                maxFileTitle = fileTitle.Capacity,
                title = title,
                defaultExtension = extension,
                flags = flags
            };
        }
#endif

        private static string Result(string operation, string contents = null, bool success = false,
            bool cancelled = false, string message = null)
        {
            return JsonUtility.ToJson(new RecordPickerResponse
            {
                operation = operation,
                contents = contents,
                success = success,
                cancelled = cancelled,
                message = message
            });
        }
    }
}
