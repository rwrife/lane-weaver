using System;
using System.IO;
using UnityEngine;
using UnityEngine.InputSystem;
using Weaver.Core;

namespace Weaver.Persistence
{
    [Serializable]
    public sealed class PlayerSettingsData
    {
        public bool reducedMotion;
        public bool limitFlashes = true;
        public bool highContrast;
        public bool tiltSteering;
        public bool muteAll;
        public float musicVolume = 0.65f;
        public float sfxVolume = 0.7f;
        public float textScale = 1f;
        public Key leftKey = Key.A;
        public Key rightKey = Key.D;
        public RouteId route = RouteId.DesertCanyon;
    }

    public sealed class SettingsStore
    {
        private const string FileName = "settings.json";
        private readonly string _path;

        public SettingsStore(string rootPath = null)
        {
            _path = Path.Combine(rootPath ?? Application.persistentDataPath, FileName);
        }

        public PlayerSettingsData Load()
        {
            if (!File.Exists(_path)) return new PlayerSettingsData();

            try
            {
                PlayerSettingsData settings = JsonUtility.FromJson<PlayerSettingsData>(File.ReadAllText(_path));
                if (settings == null) throw new InvalidDataException("Settings file is empty.");
                settings.textScale = float.IsNaN(settings.textScale) || float.IsInfinity(settings.textScale)
                    ? 1f
                    : Mathf.Clamp(settings.textScale, 0.8f, 1.6f);
                settings.musicVolume = float.IsNaN(settings.musicVolume) || float.IsInfinity(settings.musicVolume)
                    ? 0.65f
                    : Mathf.Clamp01(settings.musicVolume);
                settings.sfxVolume = float.IsNaN(settings.sfxVolume) || float.IsInfinity(settings.sfxVolume)
                    ? 0.7f
                    : Mathf.Clamp01(settings.sfxVolume);
                if (!Enum.IsDefined(typeof(Key), settings.leftKey)) settings.leftKey = Key.A;
                if (!Enum.IsDefined(typeof(Key), settings.rightKey)) settings.rightKey = Key.D;
                if (!Enum.IsDefined(typeof(RouteId), settings.route)) settings.route = RouteId.DesertCanyon;
                return settings;
            }
            catch (Exception exception) when (exception is IOException || exception is UnauthorizedAccessException || exception is ArgumentException)
            {
                Debug.LogWarning("Saved settings could not be loaded: " + exception.Message);
                return new PlayerSettingsData();
            }
        }

        public void Save(PlayerSettingsData settings)
        {
            if (settings == null) throw new ArgumentNullException(nameof(settings));

            string directory = Path.GetDirectoryName(_path);
            if (!Directory.Exists(directory)) Directory.CreateDirectory(directory);

            string temporaryPath = _path + ".tmp";
            File.WriteAllText(temporaryPath, JsonUtility.ToJson(settings, true));
            if (File.Exists(_path)) File.Replace(temporaryPath, _path, null);
            else File.Move(temporaryPath, _path);
        }
    }
}
