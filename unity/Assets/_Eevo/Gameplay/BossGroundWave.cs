using Eevo.Core;
using UnityEngine;

namespace Eevo.Gameplay
{
    /// <summary>
    /// Low ground shockwave that strictly enforces D-87: CanParry is always false.
    /// Players must jump over it rather than trying to light or heavy parry.
    /// </summary>
    [RequireComponent(typeof(Collider))]
    public sealed class BossGroundWave : MonoBehaviour
    {
        public bool CanParry => false;
        public ThreatKind Threat => ThreatKind.BossGroundWave;

        [SerializeField] private float _speed = 11.0f;
        [SerializeField] private float _directionX = -1.0f;
        [SerializeField] private float _lifetimeSeconds = 3.2f;

        private float _age;

        private void Awake()
        {
            var col = GetComponent<Collider>();
            if (col != null) col.isTrigger = true;
        }

        /// <summary>Configures wave travel speed and horizontal sign along the Z = 0 deck.</summary>
        public void Launch(float directionX, float speed = 11.0f, float lifetimeSeconds = 3.2f)
        {
            _directionX = directionX >= 0.0f ? 1.0f : -1.0f;
            _speed = Mathf.Max(0.5f, speed);
            _lifetimeSeconds = Mathf.Max(0.25f, lifetimeSeconds);
            _age = 0.0f;
        }

        private void Update()
        {
            float dt = Time.deltaTime;
            if (dt <= 0.0f) return;

            _age += dt;
            if (_age >= _lifetimeSeconds)
            {
                Destroy(gameObject);
                return;
            }

            Vector3 p = transform.position;
            p.x += _directionX * _speed * dt;
            p.z = 0.0f;
            transform.position = p;
        }
    }
}
