using UnityEngine;

namespace Weaver.Physics
{
    public sealed class RoadSegmentPool : MonoBehaviour
    {
        private const int SegmentCount = 8;
        private const float SegmentLength = 16f;
        private readonly GameObject[] _segments = new GameObject[SegmentCount];

        public void Initialize(Material roadMaterial, Material markingMaterial)
        {
            for (int i = 0; i < SegmentCount; i++)
            {
                GameObject segment = GameObject.CreatePrimitive(PrimitiveType.Cube);
                segment.name = "Road segment " + i;
                segment.transform.SetParent(transform, false);
                segment.transform.localScale = new Vector3(12f, 0.2f, SegmentLength);
                segment.transform.localPosition = new Vector3(0f, -0.15f, i * SegmentLength);
                segment.GetComponent<Renderer>().sharedMaterial = roadMaterial;
                RemoveCollider(segment);

                for (int lane = 0; lane < 2; lane++)
                {
                    GameObject stripe = GameObject.CreatePrimitive(PrimitiveType.Cube);
                    stripe.name = "Lane marking";
                    stripe.transform.SetParent(segment.transform, false);
                    stripe.transform.localScale = new Vector3(0.08f, 0.03f, SegmentLength * 0.45f);
                    stripe.transform.localPosition = new Vector3((lane - 0.5f) * 4f, 0.11f, 0f);
                    stripe.GetComponent<Renderer>().sharedMaterial = markingMaterial;
                    RemoveCollider(stripe);
                }

                _segments[i] = segment;
            }
        }

        public void Tick(float distance)
        {
            for (int i = 0; i < _segments.Length; i++)
            {
                Transform segment = _segments[i].transform;
                Vector3 position = segment.position;
                position.z -= distance;
                if (position.z < -SegmentLength) position.z += SegmentLength * SegmentCount;
                segment.position = position;
            }
        }

        private static void RemoveCollider(GameObject target)
        {
            Collider collider = target.GetComponent<Collider>();
            if (collider != null) Object.Destroy(collider);
        }
    }
}
