using Eevo.Core;
using UnityEngine;
using NumVec2 = System.Numerics.Vector2;

namespace Eevo.Gameplay
{
    /// <summary>
    /// Applies the 4-parameter RoomEnv contract (D-85) when EEVO-03 enters a chamber volume.
    /// Keeps ship seed label metadata cleanly scoped without per-room bespoke scripts.
    /// </summary>
    [RequireComponent(typeof(BoxCollider))]
    public sealed class RoomEnvZone : MonoBehaviour
    {
        [SerializeField] private string _zoneLabel = "Zero-G Chamber";
        [SerializeField] private int _chimeSeedNumber = 53;
        [SerializeField] private float _gravityG = 0.0f;
        [SerializeField] private bool _inVacuum;
        [SerializeField] private Vector2 _windVec = Vector2.zero;
        [SerializeField] private bool _powered = true;

        private EevoController _occupant;

        public string ZoneLabel => _zoneLabel;
        public string ShipSeedId => ChimeSeed.FormatId(_chimeSeedNumber);

        /// <summary>Constructs the immutable Core RoomEnv snapshot for this chamber.</summary>
        public RoomEnv CurrentEnv => new RoomEnv(
            _gravityG,
            _inVacuum,
            new NumVec2(_windVec.x, _windVec.y),
            _powered);

        private void Awake()
        {
            var box = GetComponent<BoxCollider>();
            if (box != null) box.isTrigger = true;
        }

        /// <summary>Initializes zone parameters from Editor builder code.</summary>
        public void Configure(string label, int chimeSeedNumber, float gravityG, bool inVacuum, Vector2 windVec, bool powered = true)
        {
            _zoneLabel = label;
            _chimeSeedNumber = ChimeSeed.NormalizeIndex(chimeSeedNumber);
            _gravityG = Mathf.Max(0.0f, gravityG);
            _inVacuum = inVacuum;
            _windVec = windVec;
            _powered = powered;
        }

        /// <summary>Allows live vertical-slice HUD toggles to update chamber environment immediately.</summary>
        public void SetOverride(float? gravityG = null, bool? inVacuum = null, bool? powered = null)
        {
            if (gravityG.HasValue) _gravityG = Mathf.Max(0.0f, gravityG.Value);
            if (inVacuum.HasValue) _inVacuum = inVacuum.Value;
            if (powered.HasValue) _powered = powered.Value;

            if (_occupant != null)
            {
                _occupant.SetRoomEnv(CurrentEnv, _zoneLabel);
            }
        }

        private void OnTriggerEnter(Collider other)
        {
            var player = other != null ? other.GetComponentInParent<EevoController>() : null;
            if (player == null) return;
            _occupant = player;
            player.SetRoomEnv(CurrentEnv, _zoneLabel);
        }

        private void OnTriggerExit(Collider other)
        {
            var player = other != null ? other.GetComponentInParent<EevoController>() : null;
            if (player == null || player != _occupant) return;
            _occupant = null;
            player.ClearZoneEnv();
        }
    }
}
