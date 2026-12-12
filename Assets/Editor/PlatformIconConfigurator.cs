using UnityEditor;
using UnityEditor.Android;
using UnityEditor.Build;
using UnityEditor.iOS;
using UnityEngine;

namespace LaneWeaver.Editor
{
    [InitializeOnLoad]
    internal static class PlatformIconConfigurator
    {
        private const string IconPath = "Assets/PlatformIcons/LaneWeaverIcon.png";

        static PlatformIconConfigurator()
        {
            EditorApplication.delayCall += Configure;
        }

        [MenuItem("Lane Weaver/Configure platform icons")]
        private static void Configure()
        {
            Texture2D icon = AssetDatabase.LoadAssetAtPath<Texture2D>(IconPath);
            if (icon == null)
            {
                Debug.LogError("Platform icon source is missing: " + IconPath);
                return;
            }

            NamedBuildTarget standalone = NamedBuildTarget.Standalone;
            int[] sizes = PlayerSettings.GetIconSizes(standalone, IconKind.Application);
            if (sizes.Length == 0)
            {
                Debug.LogError("Unity returned no Standalone application icon sizes.");
                return;
            }

            var standaloneIcons = new Texture2D[sizes.Length];
            for (int i = 0; i < standaloneIcons.Length; i++) standaloneIcons[i] = icon;
            PlayerSettings.SetIcons(standalone, standaloneIcons, IconKind.Application);

            SetPlatformIcons(NamedBuildTarget.Android, AndroidPlatformIconKind.Legacy, icon);
            SetPlatformIcons(NamedBuildTarget.Android, AndroidPlatformIconKind.Round, icon);
            SetAdaptiveAndroidIcons(icon);
            SetPlatformIcons(NamedBuildTarget.iOS, iOSPlatformIconKind.Application, icon);
            SetPlatformIcons(NamedBuildTarget.iOS, iOSPlatformIconKind.Marketing, icon);
            AssetDatabase.SaveAssets();
        }

        private static void SetPlatformIcons(NamedBuildTarget target, PlatformIconKind kind, Texture2D texture)
        {
            PlatformIcon[] icons = PlayerSettings.GetPlatformIcons(target, kind);
            if (icons.Length == 0)
            {
                Debug.LogError("Unity returned no icon slots for " + target + " " + kind);
                return;
            }

            for (int i = 0; i < icons.Length; i++) icons[i].SetTexture(texture);
            PlayerSettings.SetPlatformIcons(target, kind, icons);
        }

        private static void SetAdaptiveAndroidIcons(Texture2D texture)
        {
            PlatformIcon[] icons = PlayerSettings.GetPlatformIcons(NamedBuildTarget.Android, AndroidPlatformIconKind.Adaptive);
            if (icons.Length == 0)
            {
                Debug.LogError("Unity returned no Android adaptive icon slots.");
                return;
            }

            Texture2D[] layers = { texture, texture };
            for (int i = 0; i < icons.Length; i++) icons[i].SetTextures(layers);
            PlayerSettings.SetPlatformIcons(NamedBuildTarget.Android, AndroidPlatformIconKind.Adaptive, icons);
        }
    }
}
