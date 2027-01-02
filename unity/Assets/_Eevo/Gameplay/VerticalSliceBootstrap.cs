using Eevo.Core;
using UnityEngine;
using UnityEngine.InputSystem;

namespace Eevo.Gameplay
{
    /// <summary>
    /// Minimal translucent glass runtime HUD & test harness for the boss-free vertical slice.
    /// Exposes D-06 instant respawn, D-79/D-92b 0.0g & vacuum toggles, D-85 outage lighting check,
    /// and manual triggers for swallowable bolts, unparryable ground waves, and red-laser pulses.
    /// </summary>
    public sealed class VerticalSliceBootstrap : MonoBehaviour
    {
        [SerializeField] private EevoController _player;
        [SerializeField] private TestHazardLauncher _turret;
        [SerializeField] private Light _keyLight;
        [SerializeField] private RoomEnvZone _zeroGChamber;

        private float _baseKeyIntensity = 1.6f;
        private Color _baseAmbientColor = new Color(0.18f, 0.24f, 0.30f, 1.0f);
        private bool _powerZoneToggle;

        private GUIStyle _cardStyle;
        private GUIStyle _titleStyle;
        private GUIStyle _labelStyle;
        private GUIStyle _buttonStyle;
        private Texture2D _panelTex;

        public void Configure(EevoController player, TestHazardLauncher turret, Light keyLight, RoomEnvZone zeroGChamber)
        {
            _player = player;
            _turret = turret;
            _keyLight = keyLight;
            _zeroGChamber = zeroGChamber;
        }

        private void Awake()
        {
            if (_player == null) _player = FindFirstObjectByType<EevoController>();
            if (_turret == null) _turret = FindFirstObjectByType<TestHazardLauncher>();
            if (_zeroGChamber == null) _zeroGChamber = FindFirstObjectByType<RoomEnvZone>();
            if (_keyLight != null) _baseKeyIntensity = _keyLight.intensity;
            _baseAmbientColor = RenderSettings.ambientLight;
        }

        private void OnDestroy()
        {
            if (_panelTex != null) Destroy(_panelTex);
        }

        private void Update()
        {
            if (_player == null) return;

            var kb = Keyboard.current;
            if (kb != null)
            {
                if (kb.rKey.wasPressedThisFrame) _player.Respawn();
                if (kb.gKey.wasPressedThisFrame) ToggleZeroG();
                if (kb.vKey.wasPressedThisFrame) ToggleVacuum();
                if (kb.pKey.wasPressedThisFrame) TogglePower();
                if (kb.digit1Key.wasPressedThisFrame && _turret != null) _turret.SpawnSwallowableBolt();
                if (kb.digit2Key.wasPressedThisFrame && _turret != null) _turret.SpawnGroundWave();
                if (kb.digit3Key.wasPressedThisFrame) _player.TriggerRedLaserTestPulse();
            }

            // D-85: Never let power outage drop scene legibility below 25% cool ambient fill.
            float factor = _player.CurrentEnv.AmbientBrightnessFactor;
            if (_keyLight != null)
            {
                _keyLight.intensity = Mathf.Lerp(_keyLight.intensity, _baseKeyIntensity * factor, Time.unscaledDeltaTime * 5.0f);
            }
            RenderSettings.ambientLight = Color.Lerp(RenderSettings.ambientLight, _baseAmbientColor * Mathf.Max(0.25f, factor), Time.unscaledDeltaTime * 5.0f);
        }

        private void ToggleZeroG()
        {
            if (_player == null) return;
            float nextG = _player.CurrentEnv.IsZeroG ? 1.0f : 0.0f;
            _player.SetGlobalTestOverride(nextG, null, null);
        }

        private void ToggleVacuum()
        {
            if (_player == null) return;
            bool nextVac = !_player.CurrentEnv.InVacuum;
            _player.SetGlobalTestOverride(null, nextVac, null);
            if (_zeroGChamber != null) _zeroGChamber.SetOverride(inVacuum: nextVac);
        }

        private void TogglePower()
        {
            if (_player == null) return;
            bool nextPow = !_player.CurrentEnv.Powered;
            _powerZoneToggle = nextPow;
            _player.SetGlobalTestOverride(null, null, nextPow);
            _player.SetPowerZoneActive(nextPow);
            if (_zeroGChamber != null) _zeroGChamber.SetOverride(powered: nextPow);
        }

        private void EnsureStyles()
        {
            if (_cardStyle != null) return;

            _panelTex = new Texture2D(1, 1);
            _panelTex.SetPixel(0, 0, new Color(0.05f, 0.09f, 0.13f, 0.72f));
            _panelTex.Apply();

            _cardStyle = new GUIStyle(GUI.skin.box)
            {
                normal = { background = _panelTex },
                padding = new RectOffset(14, 14, 10, 10)
            };

            _titleStyle = new GUIStyle(GUI.skin.label)
            {
                fontSize = 15,
                fontStyle = FontStyle.Bold,
                normal = { textColor = new Color(0.95f, 0.91f, 0.80f, 1.0f) }
            };

            _labelStyle = new GUIStyle(GUI.skin.label)
            {
                fontSize = 12,
                normal = { textColor = new Color(0.84f, 0.90f, 0.94f, 1.0f) }
            };

            _buttonStyle = new GUIStyle(GUI.skin.button)
            {
                fontSize = 11
            };
        }

        private void OnGUI()
        {
            if (_player == null) return;
            EnsureStyles();

            GUILayout.BeginArea(new Rect(18, 18, 360, 275), _cardStyle);
            GUILayout.Label($"EEVO-03  ·  {_player.ShipSeedId}  (1u ≈ 20cm)", _titleStyle);

            RoomEnv env = _player.CurrentEnv;
            GUILayout.Label($"Zone: {_player.ActiveZoneLabel}", _labelStyle);
            GUILayout.Label($"State: {_player.CurrentStateLabel}", _labelStyle);
            GUILayout.Label($"HP: {_player.Hp} / {_player.MaxHp}   |   Overcharge: {_player.Energy.OverchargeSlotCount} / {_player.Energy.OverchargeMaxSlots}", _labelStyle);

            string energyState = _player.Energy.InPowerZone
                ? "POWER ZONE"
                : (_player.Energy.IsExhausted ? "EXHAUSTED (AUTO-REGEN)" : (_player.Energy.IsRegenerating ? "REGEN" : "ACTIVE"));
            GUILayout.Label($"Energy: {_player.Energy.NormalEnergy:0}/{_player.Energy.MaxNormalEnergy:0}  [{energyState}]", _labelStyle);

            Rect barRect = GUILayoutUtility.GetRect(320, 10);
            GUI.color = new Color(0.12f, 0.20f, 0.28f, 0.9f);
            GUI.DrawTexture(barRect, Texture2D.whiteTexture);
            GUI.color = _player.Energy.IsExhausted
                ? new Color(0.95f, 0.35f, 0.30f, 1.0f)
                : new Color(0.28f, 0.78f, 0.98f, 1.0f);
            GUI.DrawTexture(new Rect(barRect.x, barRect.y, barRect.width * _player.Energy.NormalRatio, barRect.height), Texture2D.whiteTexture);
            GUI.color = Color.white;

            GUILayout.Space(6);
            GUILayout.Label($"Env: {env.GravityG:0.0}g  |  {(env.InVacuum ? "VACUUM (0 drag)" : "AIR")}  |  {(env.Powered ? "POWERED" : "OUTAGE (>=25%)")}", _labelStyle);
            GUILayout.Label($"Info: {_player.LastFeedback}", _labelStyle);

            GUILayout.Space(6);
            GUILayout.BeginHorizontal();
            if (GUILayout.Button("R · Respawn", _buttonStyle)) _player.Respawn();
            if (GUILayout.Button("G · 0.0g", _buttonStyle)) ToggleZeroG();
            if (GUILayout.Button("V · Vacuum", _buttonStyle)) ToggleVacuum();
            if (GUILayout.Button("P · Power", _buttonStyle)) TogglePower();
            GUILayout.EndHorizontal();

            GUILayout.BeginHorizontal();
            if (GUILayout.Button("1 · Bolt (LB)", _buttonStyle) && _turret != null) _turret.SpawnSwallowableBolt();
            if (GUILayout.Button("2 · Wave (Jump)", _buttonStyle) && _turret != null) _turret.SpawnGroundWave();
            if (GUILayout.Button("3 · Laser (B+LB)", _buttonStyle)) _player.TriggerRedLaserTestPulse();
            GUILayout.EndHorizontal();
            GUILayout.EndArea();
        }
    }
}
