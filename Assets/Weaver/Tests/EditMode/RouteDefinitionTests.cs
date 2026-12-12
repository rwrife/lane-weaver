using NUnit.Framework;
using UnityEngine;
using Weaver.Core;
using Weaver.Routes;

namespace Weaver.Tests.EditMode
{
    public sealed class RouteDefinitionTests
    {
        [TestCase(RouteId.DesertCanyon, "Desert Canyon", 1)]
        [TestCase(RouteId.NeonTunnel, "Neon Tunnel", 0)]
        [TestCase(RouteId.CoastalMetropolis, "Coastal Metropolis", 0)]
        public void BuiltInRoutesHaveDistinctPresentationProfiles(RouteId routeId, string expectedName, int qualityTier)
        {
            RouteDefinition route = RouteDefinition.Create(routeId);
            try
            {
                Assert.AreEqual(routeId, route.routeId);
                Assert.AreEqual(expectedName, route.routeName);
                Assert.AreEqual(4, route.trafficColors.Length);
                Assert.AreEqual(qualityTier, route.mobileQualityTier);
                Assert.Greater(route.ambientToneHz, 0f);
            }
            finally
            {
                Object.DestroyImmediate(route);
            }
        }
    }
}
