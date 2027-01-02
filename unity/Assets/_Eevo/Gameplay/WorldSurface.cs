using UnityEngine;

namespace Eevo.Gameplay
{
    public enum SurfaceType
    {
        Solid = 0,
        Brittle = 1,
        OrangeBounce = 2,
        HazardBounce = 3,
        Magnetic = 4
    }

    /// <summary>
    /// Attaches surface semantics (solid, brittle breakable, orange bounce, hazard parry-bounce,
    /// and magnetic rail) to world geometry so physics stays decoupled from mesh naming.
    /// </summary>
    public sealed class WorldSurface : MonoBehaviour
    {
        [SerializeField] private SurfaceType _surfaceType = SurfaceType.Solid;
        [SerializeField] private float _bounceSpeed = 16.5f;
        [SerializeField] private Vector2 _normalHint = Vector2.zero;
        [SerializeField] private bool _isBroken;

        private Collider _cachedCollider;
        private Renderer[] _cachedRenderers;

        public SurfaceType SurfaceType => _surfaceType;
        public float BounceSpeed => _bounceSpeed;
        public Vector2 NormalHint => _normalHint;
        public bool IsBroken => _isBroken;

        private void Awake()
        {
            _cachedCollider = GetComponent<Collider>();
            _cachedRenderers = GetComponentsInChildren<Renderer>(true);
        }

        /// <summary>Configures surface metadata from the Editor builder or runtime spawners.</summary>
        public void Configure(SurfaceType type, float bounceSpeed = 16.5f, Vector2 normalHint = default)
        {
            _surfaceType = type;
            _bounceSpeed = bounceSpeed;
            _normalHint = normalHint;
        }

        /// <summary>Breaks a brittle barrier without destroying it so R-key respawn can restore cleanly.</summary>
        public bool TryBreak()
        {
            if (_surfaceType != SurfaceType.Brittle || _isBroken) return false;
            _isBroken = true;
            SetActiveVisualsAndCollider(false);
            return true;
        }

        /// <summary>Restores brittle blocks during lossless instant respawn (D-06).</summary>
        public void Restore()
        {
            if (!_isBroken) return;
            _isBroken = false;
            SetActiveVisualsAndCollider(true);
        }

        private void SetActiveVisualsAndCollider(bool visible)
        {
            if (_cachedCollider != null) _cachedCollider.enabled = visible;
            if (_cachedRenderers == null) return;
            for (int i = 0; i < _cachedRenderers.Length; i++)
            {
                if (_cachedRenderers[i] != null) _cachedRenderers[i].enabled = visible;
            }
        }
    }
}
