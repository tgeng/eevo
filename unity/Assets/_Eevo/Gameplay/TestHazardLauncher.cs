using UnityEngine;

namespace Eevo.Gameplay
{
    /// <summary>
    /// Simple playground turret for verifying swallowable bolts (D-60 / D-87)
    /// and unparryable ground waves (D-87) without building a Boss encounter.
    /// </summary>
    public sealed class TestHazardLauncher : MonoBehaviour
    {
        [SerializeField] private Transform _boltMuzzle;
        [SerializeField] private Transform _waveOrigin;
        [SerializeField] private bool _autoFireBolts;
        [SerializeField] private float _autoFireInterval = 3.2f;
        [SerializeField] private float _boltSpeed = 8.2f;
        [SerializeField] private float _waveSpeed = 10.5f;

        private float _cooldown;
        private Shader _cachedUnlitShader;
        private Material _boltMaterial;
        private Material _waveMaterial;

        public bool AutoFireBolts
        {
            get => _autoFireBolts;
            set => _autoFireBolts = value;
        }

        private void Awake()
        {
            _cachedUnlitShader = Shader.Find("Universal Render Pipeline/Unlit") ?? Shader.Find("Standard");
            _boltMaterial = CreateSharedMaterial(new Color(0.95f, 0.42f, 0.25f, 1.0f));
            _waveMaterial = CreateSharedMaterial(new Color(0.92f, 0.20f, 0.26f, 1.0f));
        }

        private void OnDestroy()
        {
            if (_boltMaterial != null) Destroy(_boltMaterial);
            if (_waveMaterial != null) Destroy(_waveMaterial);
        }

        /// <summary>Assigns muzzle and floor-wave origins from Editor builder.</summary>
        public void ConfigureOrigins(Transform boltMuzzle, Transform waveOrigin)
        {
            _boltMuzzle = boltMuzzle;
            _waveOrigin = waveOrigin;
        }

        private void Update()
        {
            if (!_autoFireBolts) return;
            _cooldown -= Time.deltaTime;
            if (_cooldown <= 0.0f)
            {
                _cooldown = Mathf.Max(1.0f, _autoFireInterval);
                SpawnSwallowableBolt();
            }
        }

        /// <summary>Spawns a slow glowing bolt aimed left across the entry parry lane.</summary>
        public EnemyProjectile SpawnSwallowableBolt()
        {
            Vector3 pos = _boltMuzzle != null ? _boltMuzzle.position : transform.position + Vector3.left * 0.8f;
            pos.z = 0.0f;

            var go = GameObject.CreatePrimitive(PrimitiveType.Sphere);
            go.name = "TestSwallowableBolt";
            go.transform.position = pos;
            go.transform.localScale = Vector3.one * 0.56f;

            ApplySharedMaterial(go, _boltMaterial);
            var proj = go.AddComponent<EnemyProjectile>();
            proj.Launch(new Vector2(-_boltSpeed, 0.0f), reflectedByPlayer: false, lifetimeSeconds: 5.5f);
            return proj;
        }

        /// <summary>Spawns an unparryable low ground shockwave (D-87: jump to evade).</summary>
        public BossGroundWave SpawnGroundWave()
        {
            Vector3 pos = _waveOrigin != null ? _waveOrigin.position : new Vector3(transform.position.x - 0.8f, 0.35f, 0.0f);
            pos.z = 0.0f;

            var go = GameObject.CreatePrimitive(PrimitiveType.Cube);
            go.name = "TestGroundWave";
            go.transform.position = pos;
            go.transform.localScale = new Vector3(1.1f, 0.72f, 0.65f);

            ApplySharedMaterial(go, _waveMaterial);
            var wave = go.AddComponent<BossGroundWave>();
            wave.Launch(-1.0f, _waveSpeed, lifetimeSeconds: 3.0f);
            return wave;
        }

        private Material CreateSharedMaterial(Color color)
        {
            if (_cachedUnlitShader == null) return null;
            var mat = new Material(_cachedUnlitShader);
            if (mat.HasProperty("_BaseColor")) mat.SetColor("_BaseColor", color);
            if (mat.HasProperty("_Color")) mat.SetColor("_Color", color);
            return mat;
        }

        private static void ApplySharedMaterial(GameObject go, Material sharedMat)
        {
            var r = go.GetComponent<Renderer>();
            if (r != null && sharedMat != null)
            {
                r.sharedMaterial = sharedMat;
            }
        }
    }
}
