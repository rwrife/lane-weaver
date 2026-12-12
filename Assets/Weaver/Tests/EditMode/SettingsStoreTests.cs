using System;
using System.IO;
using NUnit.Framework;
using Weaver.Persistence;
using UnityEngine.InputSystem;

namespace Weaver.Tests.EditMode
{
    public sealed class SettingsStoreTests
    {
        private string _root;

        [SetUp]
        public void SetUp()
        {
            _root = Path.Combine(Path.GetTempPath(), "LaneWeaverSettings-" + Guid.NewGuid().ToString("N"));
        }

        [TearDown]
        public void TearDown()
        {
            if (Directory.Exists(_root)) Directory.Delete(_root, true);
        }

        [Test]
        public void SettingsRoundTripAndClampTextScale()
        {
            var store = new SettingsStore(_root);
            store.Save(new PlayerSettingsData
            {
                reducedMotion = true,
                limitFlashes = false,
                highContrast = true,
                tiltSteering = true,
                textScale = 1.4f,
                leftKey = Key.Q,
                rightKey = Key.E,
                route = Weaver.Core.RouteId.NeonTunnel
            });

            PlayerSettingsData loaded = store.Load();
            Assert.IsTrue(loaded.reducedMotion);
            Assert.IsFalse(loaded.limitFlashes);
            Assert.IsTrue(loaded.highContrast);
            Assert.IsTrue(loaded.tiltSteering);
            Assert.AreEqual(1.4f, loaded.textScale, 0.001f);
            Assert.AreEqual(Key.Q, loaded.leftKey);
            Assert.AreEqual(Key.E, loaded.rightKey);
            Assert.AreEqual(Weaver.Core.RouteId.NeonTunnel, loaded.route);
        }

        [Test]
        public void MissingSettingsUseAccessibleDefaults()
        {
            PlayerSettingsData settings = new SettingsStore(_root).Load();
            Assert.IsTrue(settings.limitFlashes);
            Assert.IsFalse(settings.tiltSteering);
            Assert.AreEqual(1f, settings.textScale);
            Assert.AreEqual(Key.A, settings.leftKey);
            Assert.AreEqual(Key.D, settings.rightKey);
            Assert.AreEqual(Weaver.Core.RouteId.DesertCanyon, settings.route);
        }
    }
}
