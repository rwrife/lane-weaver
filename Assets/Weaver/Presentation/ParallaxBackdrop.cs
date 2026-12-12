using UnityEngine;

namespace Weaver.Presentation
{
    public sealed class ParallaxBackdrop : MonoBehaviour
    {
        private const int ObjectCount = 10;
        private const float RepeatLength = 28f;
        private readonly Transform[] _objects = new Transform[ObjectCount];
        private readonly Material[] _materials = new Material[3];

        public void Initialize(Color nearColor, Color middleColor, Color farColor)
        {
            SetPalette(nearColor, middleColor, farColor);

            for (int i = 0; i < ObjectCount; i++)
            {
                float height = 5f + (i % 4) * 2.2f;
                float width = 4f + (i % 3) * 2f;
                int side = i % 2 == 0 ? -1 : 1;
                GameObject backdrop = GameObject.CreatePrimitive(i % 3 == 0 ? PrimitiveType.Cube : PrimitiveType.Cylinder);
                backdrop.name = "Parallax skyline " + i;
                backdrop.transform.SetParent(transform, false);
                backdrop.transform.localPosition = new Vector3(side * (10f + width * 0.55f), height * 0.5f - 0.2f, i * (RepeatLength / 2f));
                backdrop.transform.localScale = new Vector3(width, height, 2.5f + (i % 2));
                backdrop.GetComponent<Renderer>().sharedMaterial = _materials[i % _materials.Length];
                Collider collider = backdrop.GetComponent<Collider>();
                if (collider != null) Destroy(collider);
                _objects[i] = backdrop.transform;
            }
        }

        public void SetPalette(Color nearColor, Color middleColor, Color farColor)
        {
            Color[] colors = { nearColor, middleColor, farColor };
            for (int i = 0; i < _materials.Length; i++)
            {
                if (_materials[i] == null) _materials[i] = CreateMaterial(colors[i]);
                else _materials[i].color = colors[i];
            }
        }

        public void Tick(float roadTravel, bool reducedMotion)
        {
            float speed = roadTravel * (reducedMotion ? 0.04f : 0.12f);
            for (int i = 0; i < _objects.Length; i++)
            {
                Vector3 position = _objects[i].localPosition;
                position.z -= speed;
                if (position.z < -RepeatLength) position.z += RepeatLength * (ObjectCount / 2f);
                _objects[i].localPosition = position;
            }
        }

        private static Material CreateMaterial(Color color)
        {
            Shader shader = Shader.Find("Universal Render Pipeline/Lit");
            if (shader == null) shader = Shader.Find("Standard");
            if (shader == null) throw new System.InvalidOperationException("No supported render shader is available.");
            var material = new Material(shader) { color = color };
            return material;
        }

        private void OnDestroy()
        {
            for (int i = 0; i < _materials.Length; i++)
                if (_materials[i] != null) Destroy(_materials[i]);
        }
    }
}
