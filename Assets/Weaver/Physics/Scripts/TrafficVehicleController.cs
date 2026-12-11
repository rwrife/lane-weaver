using UnityEngine;

namespace Weaver.Physics
{
    public sealed class TrafficVehicleController : MonoBehaviour
    {
        public int Lane { get; private set; }
        public bool IsActive { get; private set; }
        public float PreviousZ { get; private set; }

        public void Spawn(int lane, float laneWidth, float z)
        {
            Lane = lane;
            IsActive = true;
            PreviousZ = z;
            transform.position = new Vector3((lane - 1) * laneWidth, 0.65f, z);
            gameObject.SetActive(true);
        }

        public void Tick(float distance)
        {
            if (!IsActive) return;
            PreviousZ = transform.position.z;
            Vector3 position = transform.position;
            position.z -= distance;
            transform.position = position;
            if (position.z < -8f) Despawn();
        }

        public void Despawn()
        {
            IsActive = false;
            gameObject.SetActive(false);
        }
    }
}
