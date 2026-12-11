using UnityEngine;

namespace Weaver.Routes
{
    [CreateAssetMenu(menuName = "Lane Weaver/Route Definition")]
    public sealed class RouteDefinition : ScriptableObject
    {
        public string routeName = "Desert Canyon";
        public Color skyColor = new Color(0.93f, 0.52f, 0.28f);
        public Color roadColor = new Color(0.12f, 0.14f, 0.18f);
        public Color markingColor = new Color(1f, 0.75f, 0.26f);
        public Color sceneryColor = new Color(0.68f, 0.28f, 0.15f);
        [Range(0f, 1f)] public float difficulty = 0.25f;
    }
}
