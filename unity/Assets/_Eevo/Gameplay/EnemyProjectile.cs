using Eevo.Core;
using UnityEngine;

namespace Eevo.Gameplay
{
    /// <summary>
    /// Swallowable projectile (D-60 / D-87). Only light LB parry captures it into real-time pause;
    /// heavy B+LB deflects it away without entering swallow aim mode.
    /// </summary>
    [RequireComponent(typeof(Collider))]
    public sealed class EnemyProjectile : MonoBehaviour
    {
        public bool CanSwallow { get; private set; } = true;
        public bool CanParry { get; private set; } = true;
        public bool IsReflectedByPlayer { get; private set; }
        public ThreatKind Threat => ThreatKind.SwallowableProjectile;

        [SerializeField] private Vector2 _velocity = new Vector2(-8.0f, 0.0f);
        [SerializeField] private float _lifetimeSeconds = 6.0f;

        private float _age;
        private Renderer _renderer;
        private MaterialPropertyBlock _mpb;

        private void Awake()
        {
            _renderer = GetComponentInChildren<Renderer>();
            _mpb = new MaterialPropertyBlock();
            var col = GetComponent<Collider>();
            if (col != null) col.isTrigger = true;
        }

        /// <summary>Initializes projectile trajectory and ownership state.</summary>
        public void Launch(Vector2 velocity, bool reflectedByPlayer = false, float lifetimeSeconds = 6.0f)
        {
            _velocity = velocity;
            IsReflectedByPlayer = reflectedByPlayer;
            CanSwallow = !reflectedByPlayer;
            CanParry = !reflectedByPlayer;
            _lifetimeSeconds = Mathf.Max(0.25f, lifetimeSeconds);
            _age = 0.0f;

            ApplyVisualTint(reflectedByPlayer
                ? new Color(1.0f, 0.88f, 0.35f, 1.0f)
                : new Color(0.95f, 0.38f, 0.25f, 1.0f));
        }

        /// <summary>Deflects projectile cleanly away when struck by heavy B+LB parry (D-87).</summary>
        public void Deflect(Vector2 newVelocity)
        {
            Launch(newVelocity, reflectedByPlayer: true, lifetimeSeconds: 4.5f);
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
            p.x += _velocity.x * dt;
            p.y += _velocity.y * dt;
            p.z = 0.0f;
            transform.position = p;
        }

        private void OnTriggerEnter(Collider other)
        {
            if (other == null) return;

            var surface = other.GetComponentInParent<WorldSurface>();
            if (surface != null)
            {
                if (IsReflectedByPlayer && surface.SurfaceType == SurfaceType.Brittle)
                {
                    surface.TryBreak();
                }
                Destroy(gameObject);
            }
        }

        private void ApplyVisualTint(Color tint)
        {
            if (_renderer == null || _mpb == null) return;
            _renderer.GetPropertyBlock(_mpb);
            _mpb.SetColor("_BaseColor", tint);
            _mpb.SetColor("_Color", tint);
            _renderer.SetPropertyBlock(_mpb);
        }
    }
}
