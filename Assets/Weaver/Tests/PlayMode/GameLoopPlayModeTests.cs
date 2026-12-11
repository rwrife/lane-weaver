using System.Collections;
using NUnit.Framework;
using UnityEngine;
using UnityEngine.TestTools;
using Weaver.Physics;
using Weaver.UI;

namespace Weaver.Tests.PlayMode
{
    public sealed class GameLoopPlayModeTests
    {
        [UnityTest]
        public IEnumerator RunStartsMovesEndsAndRestarts()
        {
            GameObject gameObject = new GameObject("Game loop test");
            LaneWeaverGame game = gameObject.AddComponent<LaneWeaverGame>();
            yield return null;

            game.StartRun();
            Assert.IsTrue(game.IsRunning);
            yield return new WaitForSeconds(0.25f);
            Assert.Greater(game.Distance, 0f);

            game.EndRun();
            Assert.IsTrue(game.IsGameOver);

            game.StartRun();
            Assert.IsTrue(game.IsRunning);
            Assert.AreEqual(0f, game.Distance);

            Object.Destroy(gameObject);
            yield return null;
        }

        [Test]
        public void MotorcycleShiftsSmoothlyBetweenLanes()
        {
            GameObject gameObject = new GameObject("Motorcycle test");
            MotorcycleController motorcycle = gameObject.AddComponent<MotorcycleController>();
            motorcycle.Initialize(3, 1);
            motorcycle.Shift(1);
            motorcycle.Tick(0.1f, 3.2f);

            Assert.AreEqual(2, motorcycle.Lane);
            Assert.Greater(motorcycle.transform.position.x, 0f);
            Object.DestroyImmediate(gameObject);
        }
    }
}
