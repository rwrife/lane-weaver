using UnityEngine;
using Weaver.Core;

namespace Weaver.Routes
{
    [CreateAssetMenu(menuName = "Lane Weaver/Route Definition")]
    public sealed class RouteDefinition : ScriptableObject
    {
        public RouteId routeId = RouteId.DesertCanyon;
        public string routeName = "Desert Canyon";
        public Color skyColor = new Color(0.93f, 0.52f, 0.28f);
        public Color roadColor = new Color(0.12f, 0.14f, 0.18f);
        public Color markingColor = new Color(1f, 0.75f, 0.26f);
        public Color sceneryColor = new Color(0.68f, 0.28f, 0.15f);
        public Color[] trafficColors =
        {
            new Color(0.91f, 0.25f, 0.18f),
            new Color(0.96f, 0.63f, 0.19f),
            new Color(0.31f, 0.62f, 0.84f),
            new Color(0.7f, 0.36f, 0.68f)
        };
        [Range(0, 2)] public int mobileQualityTier = 1;
        [Range(35f, 110f)] public float ambientToneHz = 55f;
        [Range(0f, 1f)] public float ambientNoise = 0.08f;

        public static RouteDefinition Create(RouteId routeId)
        {
            RouteDefinition route = CreateInstance<RouteDefinition>();
            route.Apply(routeId);
            return route;
        }

        private void Apply(RouteId id)
        {
            routeId = id;
            switch (id)
            {
                case RouteId.DesertCanyon:
                    routeName = "Desert Canyon";
                    skyColor = new Color(0.93f, 0.52f, 0.28f);
                    roadColor = new Color(0.12f, 0.14f, 0.18f);
                    markingColor = new Color(1f, 0.75f, 0.26f);
                    sceneryColor = new Color(0.68f, 0.28f, 0.15f);
                    trafficColors = new[]
                    {
                        new Color(0.91f, 0.25f, 0.18f), new Color(0.96f, 0.63f, 0.19f),
                        new Color(0.31f, 0.62f, 0.84f), new Color(0.7f, 0.36f, 0.68f)
                    };
                    mobileQualityTier = 1;
                    ambientToneHz = 55f;
                    ambientNoise = 0.08f;
                    break;
                case RouteId.NeonTunnel:
                    routeName = "Neon Tunnel";
                    skyColor = new Color(0.015f, 0.025f, 0.09f);
                    roadColor = new Color(0.045f, 0.055f, 0.12f);
                    markingColor = new Color(0.08f, 0.92f, 1f);
                    sceneryColor = new Color(0.12f, 0.045f, 0.2f);
                    trafficColors = new[]
                    {
                        new Color(1f, 0.1f, 0.56f), new Color(0.12f, 0.96f, 0.78f),
                        new Color(0.86f, 0.94f, 0.12f), new Color(0.38f, 0.31f, 1f)
                    };
                    mobileQualityTier = 0;
                    ambientToneHz = 82f;
                    ambientNoise = 0.03f;
                    break;
                case RouteId.CoastalMetropolis:
                    routeName = "Coastal Metropolis";
                    skyColor = new Color(0.24f, 0.62f, 0.78f);
                    roadColor = new Color(0.11f, 0.18f, 0.22f);
                    markingColor = new Color(0.94f, 0.9f, 0.68f);
                    sceneryColor = new Color(0.17f, 0.42f, 0.46f);
                    trafficColors = new[]
                    {
                        new Color(0.96f, 0.38f, 0.16f), new Color(0.98f, 0.83f, 0.28f),
                        new Color(0.26f, 0.65f, 0.74f), new Color(0.78f, 0.82f, 0.84f)
                    };
                    mobileQualityTier = 0;
                    ambientToneHz = 62f;
                    ambientNoise = 0.12f;
                    break;
                default:
                    Destroy(route);
                    throw new System.ArgumentOutOfRangeException(nameof(id));
            }
        }
    }
}
