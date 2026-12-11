using UnityEngine;
using Weaver.Core;

namespace Weaver.Physics
{
    public sealed class MotorcycleController : MonoBehaviour
    {
        [SerializeField] private float lanesPerSecond = 8f;
        private LaneMotion _motion;

        public int Lane => _motion.TargetLane;
        public float LanePosition => _motion.Position;

        public void Initialize(int laneCount, int startLane)
        {
            _motion = new LaneMotion(laneCount, startLane);
            UpdatePosition();
        }

        public void Shift(int direction)
        {
            _motion.Shift(direction);
        }

        public void Tick(float deltaTime, float laneWidth)
        {
            _motion.Tick(deltaTime, lanesPerSecond);
            transform.position = new Vector3((_motion.Position - 1f) * laneWidth, transform.position.y, transform.position.z);
        }

        public void ResetToCenter()
        {
            _motion = new LaneMotion(3, 1);
            UpdatePosition();
        }

        private void UpdatePosition()
        {
            if (_motion != null)
                transform.position = new Vector3((_motion.Position - 1f) * GameMeta.StandardLaneWidth, transform.position.y, transform.position.z);
        }
    }
}
