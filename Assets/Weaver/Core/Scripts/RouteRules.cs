#nullable disable
using System;

namespace Weaver.Core
{
    public enum RouteId
    {
        DesertCanyon,
        NeonTunnel,
        CoastalMetropolis
    }

    public static class RouteDifficulty
    {
        public static float At(RouteId route, float elapsedSeconds)
        {
            if (float.IsNaN(elapsedSeconds) || float.IsInfinity(elapsedSeconds) || elapsedSeconds < 0f)
                throw new ArgumentOutOfRangeException(nameof(elapsedSeconds));

            float initial;
            float ramp;
            float maximum;
            switch (route)
            {
                case RouteId.DesertCanyon:
                    initial = 0.25f;
                    ramp = 0.001f;
                    maximum = 0.6f;
                    break;
                case RouteId.NeonTunnel:
                    initial = 0.46f;
                    ramp = 0.0014f;
                    maximum = 0.82f;
                    break;
                case RouteId.CoastalMetropolis:
                    initial = 0.15f;
                    ramp = 0.0007f;
                    maximum = 0.42f;
                    break;
                default:
                    throw new ArgumentOutOfRangeException(nameof(route));
            }

            return Math.Min(maximum, initial + elapsedSeconds * ramp);
        }
    }
}
