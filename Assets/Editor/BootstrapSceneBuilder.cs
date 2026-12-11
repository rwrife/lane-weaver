using System.IO;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;
using UnityEngine.SceneManagement;
using Weaver.UI;

[InitializeOnLoad]
internal static class BootstrapSceneBuilder
{
    private const string ScenePath = "Assets/Scenes/Main.unity";

    static BootstrapSceneBuilder()
    {
        EditorApplication.delayCall += EnsureBootstrapScene;
    }

    private static void EnsureBootstrapScene()
    {
        if (EditorApplication.isCompiling || EditorApplication.isUpdating)
        {
            EditorApplication.delayCall += EnsureBootstrapScene;
            return;
        }

        if (!AssetDatabase.IsValidFolder("Assets/Scenes"))
            AssetDatabase.CreateFolder("Assets", "Scenes");

        if (!File.Exists(ScenePath))
        {
            Scene scene = EditorSceneManager.NewScene(NewSceneSetup.EmptyScene, NewSceneMode.Single);
            new GameObject("Lane Weaver").AddComponent<LaneWeaverGame>();
            EditorSceneManager.SaveScene(scene, ScenePath);
        }

        foreach (EditorBuildSettingsScene scene in EditorBuildSettings.scenes)
            if (scene.path == ScenePath && scene.enabled) return;

        var scenes = new EditorBuildSettingsScene[EditorBuildSettings.scenes.Length + 1];
        EditorBuildSettings.scenes.CopyTo(scenes, 0);
        scenes[scenes.Length - 1] = new EditorBuildSettingsScene(ScenePath, true);
        EditorBuildSettings.scenes = scenes;
    }
}
