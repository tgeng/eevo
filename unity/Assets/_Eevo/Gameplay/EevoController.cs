using Eevo.Core;
using UnityEngine;
using UnityEngine.InputSystem;
using NumVec2 = System.Numerics.Vector2;

namespace Eevo.Gameplay
{
    /// <summary>
    /// Thin Unity 6 MonoBehaviour adapter driving EEVO-03 from pure Eevo.Core rules.
    /// Locks 3D Rigidbody strictly to the Z = 0 plane and wires D-62 8-key controls
    /// (keyboard + gamepad) with zero InputActionAsset dependency for out-of-box testing.
    /// </summary>
    [RequireComponent(typeof(Rigidbody), typeof(CapsuleCollider))]
    public sealed class EevoController : MonoBehaviour
    {
        [Header("Visual Rig References")]
        [SerializeField] private Transform _bodyRoot;
        [SerializeField] private Transform _bellHead;
        [SerializeField] private Transform _pendulumEye;
        [SerializeField] private GameObject _ironBallVisual;
        [SerializeField] private GameObject _parryGlowVisual;
        [SerializeField] private GameObject _umbrellaWingsVisual;
        [SerializeField] private GameObject _ankleRingsVisual;
        [SerializeField] private LineRenderer _scarfLine;
        [SerializeField] private LineRenderer _swallowArrowLine;

        [Header("Environment Defaults")]
        [SerializeField] private Vector3 _spawnPosition = new Vector3(-14.5f, 2.2f, 0.0f);
        [SerializeField] private int _defaultShipSeed = 53;

        private struct InputSnapshot
        {
            public Vector2 Move;
            public bool JumpHeld;
            public bool JumpPressed;
            public bool IronHeld;
            public bool IronPressed;
            public bool ParryPressed;
            public bool DashHeld;
            public bool DashPressed;
            public bool AttackPressed;
            public bool TetherHeld;
            public bool ChimePressed;
            public bool UltimatePressed;
        }

        private const int ScarfPointCount = 8;

        private Rigidbody _rb;
        private CapsuleCollider _capsule;
        private readonly EnergyBank _energy = new EnergyBank();
        private ParryState _parryState;

        private RoomEnv _defaultEnv = RoomEnv.StandardGravity(1.0f, true);
        private RoomEnv _currentEnv = RoomEnv.StandardGravity(1.0f, true);
        private RoomEnv? _overrideEnv;
        private bool _insideZone;
        private string _zoneLabel = "Entry Stairwell (1.0g)";
        private Vector3 _gravityUp = Vector3.up;

        private int _hp = EevoConfig.MaxHp;
        private float _facingSign = 1.0f;
        private Vector2 _zeroGAimDir = Vector2.up;
        private bool _isGrounded;
        private float _coyoteTimer;
        private float _jumpBufferTimer;
        private float _dashTimer;
        private Vector2 _dashDir = Vector2.right;
        private float _attackCooldown;
        private float _hurtInvulnTimer;
        private float _knockbackTimer;
        private Vector2 _knockbackVel;
        private float _chimeFlashTimer;
        private float _ultimateFlashTimer;
        private float _orangeBounceCooldown;
        private float _ironRollAngleDeg;

        private bool _holdingIronBall;
        private bool _isGliding;
        private bool _isMagnetClamped;
        private Vector2 _magnetNormal = Vector2.down;
        private GrappleAnchorRing _activeAnchor;
        private GrappleAnchorRing _bestRing;

        private bool _swallowActive;
        private float _swallowTimer;
        private Vector2 _swallowDir = Vector2.right;

        private bool _prevLtHeld;
        private InputSnapshot _latestInput;
        private bool _pendingJumpPress;
        private bool _pendingIronPress;
        private bool _pendingParryPress;
        private bool _pendingDashPress;
        private bool _pendingAttackPress;
        private bool _pendingChimePress;
        private bool _pendingUltimatePress;

        private string _lastFeedback = "Ready · Move & jump human-scale stairwell";
        private float _feedbackTimer;
        private Vector3[] _scarfPoints;
        private Material _sharedReflectedMat;
        private Renderer _parryGlowRenderer;
        private MaterialPropertyBlock _parryMpb;

        public EnergyBank Energy => _energy;
        public int Hp => _hp;
        public int MaxHp => EevoConfig.MaxHp;
        public float FacingSign => _facingSign;
        public Vector3 WorldGravityUp => _gravityUp;
        public RoomEnv CurrentEnv => _currentEnv;
        public string ActiveZoneLabel => _zoneLabel;
        public string ShipSeedId => ChimeSeed.FormatId(_defaultShipSeed);
        public string LastFeedback => _lastFeedback;
        public bool IsSwallowAiming => _swallowActive;
        public bool IsParryWhiffLocked => _parryState.IsWhiffLocked;
        public bool IsIronBallActive => _holdingIronBall;

        public string CurrentStateLabel
        {
            get
            {
                if (_swallowActive) return "SWALLOW AIM (TIME STOP)";
                if (_parryState.WindowActive) return _parryState.ActiveTier == ParryTier.Heavy ? "HEAVY PARRY [B+LB]" : "LIGHT PARRY [LB]";
                if (_parryState.IsWhiffLocked) return "WHIFF LOCK";
                if (_activeAnchor != null) return "GRAPPLE SPRING [D-96]";
                if (_isMagnetClamped) return "MAGNET CLAMP [RT]";
                if (_dashTimer > 0.0f) return _holdingIronBall ? "IRON JET" : "DASH / JET";
                if (_holdingIronBall) return "IRON BALL [B/F]";
                if (_currentEnv.IsZeroG) return _currentEnv.InVacuum ? "0.0g VACUUM DRIFT" : "0.0g AIR GLIDE";
                if (_isGliding) return "GLIDE";
                if (_chimeFlashTimer > 0.0f) return "CHIME [Y]";
                return _isGrounded ? "GROUNDED" : "AIRBORNE";
            }
        }

        private void Awake()
        {
            _rb = GetComponent<Rigidbody>();
            _capsule = GetComponent<CapsuleCollider>();
            _rb.useGravity = false;
            _rb.constraints = RigidbodyConstraints.FreezePositionZ | RigidbodyConstraints.FreezeRotation;
            _rb.collisionDetectionMode = CollisionDetectionMode.Continuous;
            _rb.interpolation = RigidbodyInterpolation.Interpolate;

            _parryMpb = new MaterialPropertyBlock();
            if (_parryGlowVisual != null)
            {
                _parryGlowRenderer = _parryGlowVisual.GetComponentInChildren<Renderer>();
            }

            Shader unlit = Shader.Find("Universal Render Pipeline/Unlit") ?? Shader.Find("Standard");
            if (unlit != null)
            {
                _sharedReflectedMat = new Material(unlit);
                if (_sharedReflectedMat.HasProperty("_BaseColor")) _sharedReflectedMat.SetColor("_BaseColor", new Color(1.0f, 0.88f, 0.35f, 1.0f));
                if (_sharedReflectedMat.HasProperty("_Color")) _sharedReflectedMat.SetColor("_Color", new Color(1.0f, 0.88f, 0.35f, 1.0f));
            }

            _spawnPosition = new Vector3(transform.position.x, transform.position.y, 0.0f);
            InitScarf();
        }

        private void OnDisable()
        {
            RestoreTimeScaleSafely();
        }

        private void OnDestroy()
        {
            RestoreTimeScaleSafely();
            if (_sharedReflectedMat != null) Destroy(_sharedReflectedMat);
        }

        /// <summary>Wires visual rig transforms from EevoPrototypeBuilder.</summary>
        public void WireVisualRig(
            Transform bodyRoot,
            Transform bellHead,
            Transform pendulumEye,
            GameObject ironBallVisual,
            GameObject parryGlowVisual,
            GameObject umbrellaWingsVisual,
            GameObject ankleRingsVisual,
            LineRenderer scarfLine,
            LineRenderer swallowArrowLine)
        {
            _bodyRoot = bodyRoot;
            _bellHead = bellHead;
            _pendulumEye = pendulumEye;
            _ironBallVisual = ironBallVisual;
            _parryGlowVisual = parryGlowVisual;
            _umbrellaWingsVisual = umbrellaWingsVisual;
            _ankleRingsVisual = ankleRingsVisual;
            _scarfLine = scarfLine;
            _swallowArrowLine = swallowArrowLine;
        }

        public void SetSpawnPosition(Vector3 pos)
        {
            _spawnPosition = new Vector3(pos.x, pos.y, 0.0f);
        }

        public void SetRoomEnv(RoomEnv env, string label)
        {
            _insideZone = true;
            _zoneLabel = label;
            _currentEnv = _overrideEnv ?? env;
            _energy.SetInPowerZone(_currentEnv.Powered && env.Powered && _insideZone && label.Contains("Power"));
        }

        public void ClearZoneEnv()
        {
            _insideZone = false;
            _zoneLabel = "Entry Stairwell (1.0g)";
            _currentEnv = _overrideEnv ?? _defaultEnv;
            _energy.SetInPowerZone(false);
        }

        /// <summary>Live HUD test override for 0.0g, vacuum, and power-zone energy rules.</summary>
        public void SetGlobalTestOverride(float? gravityG, bool? inVacuum, bool? powered)
        {
            RoomEnv baseEnv = _overrideEnv ?? _currentEnv;
            RoomEnv next = new RoomEnv(
                gravityG ?? baseEnv.GravityG,
                inVacuum ?? baseEnv.InVacuum,
                baseEnv.WindVec,
                powered ?? baseEnv.Powered);
            _overrideEnv = next;
            _currentEnv = next;
            _energy.SetInPowerZone(next.Powered && _zoneLabel.Contains("Power"));
            SetFeedback($"Env → g={next.GravityG:0.0} {(next.InVacuum ? "VACUUM" : "AIR")} {(next.Powered ? "POWERED" : "OUTAGE")}");
        }

        /// <summary>Allows HUD button to toggle infinite power-zone energy directly.</summary>
        public void SetPowerZoneActive(bool active)
        {
            _energy.SetInPowerZone(active);
            SetFeedback(active ? "Power Zone ON (Infinite Normal, 0 Overcharge)" : "Power Zone OFF");
        }

        /// <summary>Triggers a D-83 red-laser heavy threat test pulse against current parry state.</summary>
        public void TriggerRedLaserTestPulse()
        {
            EvaluateIncomingThreat(ThreatKind.HeavyRedLaserAttack, transform.position + Vector3.right * 3.0f, null);
        }

        /// <summary>Instant lossless respawn (D-06): restores HP, energy, brittle blocks, and clears locks.</summary>
        public void Respawn()
        {
            RestoreTimeScaleSafely();
            _swallowActive = false;
            _swallowTimer = 0.0f;
            _activeAnchor = null;
            _isMagnetClamped = false;
            _holdingIronBall = false;
            _isGliding = false;
            _dashTimer = 0.0f;
            _hurtInvulnTimer = 0.0f;
            _knockbackTimer = 0.0f;
            _orangeBounceCooldown = 0.0f;
            _pendingJumpPress = false;
            _pendingIronPress = false;
            _pendingParryPress = false;
            _pendingDashPress = false;
            _pendingAttackPress = false;
            _pendingChimePress = false;
            _pendingUltimatePress = false;
            _parryState = default;
            _hp = EevoConfig.MaxHp;
            _energy.ResetFull(keepOvercharge: true);

            _rb.linearVelocity = Vector3.zero;
            transform.position = _spawnPosition;

            WorldSurface[] surfaces = FindObjectsByType<WorldSurface>(FindObjectsSortMode.None);
            for (int i = 0; i < surfaces.Length; i++)
            {
                if (surfaces[i] != null) surfaces[i].Restore();
            }

            InitScarf();
            SetFeedback("Instant Respawn (D-06) · Overcharge & state preserved");
        }

        private void Update()
        {
            if (_feedbackTimer > 0.0f)
            {
                _feedbackTimer = Mathf.Max(0.0f, _feedbackTimer - Time.unscaledDeltaTime);
            }

            InputSnapshot input = ReadInput();
            _latestInput = input;

            if (_swallowActive)
            {
                TickSwallowTimeStop(input, Time.unscaledDeltaTime);
                UpdateVisuals(Time.unscaledDeltaTime);
                return;
            }

            if (input.JumpPressed) _pendingJumpPress = true;
            if (input.IronPressed) _pendingIronPress = true;
            if (input.ParryPressed) _pendingParryPress = true;
            if (input.DashPressed) _pendingDashPress = true;
            if (input.AttackPressed) _pendingAttackPress = true;
            if (input.ChimePressed) _pendingChimePress = true;
            if (input.UltimatePressed) _pendingUltimatePress = true;

            if (Mathf.Abs(input.Move.x) > 0.15f && !_currentEnv.IsZeroG)
            {
                _facingSign = input.Move.x >= 0.0f ? 1.0f : -1.0f;
            }

            UpdateGrappleHighlight(input.Move);
            UpdateVisuals(Time.deltaTime);
        }

        private void FixedUpdate()
        {
            if (_swallowActive) return;

            float dt = Time.fixedDeltaTime;
            InputSnapshot input = _latestInput;
            input.JumpPressed = _pendingJumpPress;
            input.IronPressed = _pendingIronPress;
            input.ParryPressed = _pendingParryPress;
            input.DashPressed = _pendingDashPress;
            input.AttackPressed = _pendingAttackPress;
            input.ChimePressed = _pendingChimePress;
            input.UltimatePressed = _pendingUltimatePress;

            _pendingJumpPress = false;
            _pendingIronPress = false;
            _pendingParryPress = false;
            _pendingDashPress = false;
            _pendingAttackPress = false;
            _pendingChimePress = false;
            _pendingUltimatePress = false;

            _attackCooldown = Mathf.Max(0.0f, _attackCooldown - dt);
            _hurtInvulnTimer = Mathf.Max(0.0f, _hurtInvulnTimer - dt);
            _chimeFlashTimer = Mathf.Max(0.0f, _chimeFlashTimer - dt);
            _ultimateFlashTimer = Mathf.Max(0.0f, _ultimateFlashTimer - dt);
            _orangeBounceCooldown = Mathf.Max(0.0f, _orangeBounceCooldown - dt);

            if (input.JumpPressed) _jumpBufferTimer = EevoConfig.JumpBufferTime;
            else _jumpBufferTimer = Mathf.Max(0.0f, _jumpBufferTimer - dt);

            if (input.ChimePressed)
            {
                _chimeFlashTimer = 0.45f;
                SetFeedback("Chime Ring [Y] · 0 Energy Cost");
            }

            if (input.UltimatePressed)
            {
                TryTriggerUltimate();
            }

            if (input.ParryPressed && !_parryState.IsWhiffLocked)
            {
                if (input.IronHeld && _energy.CanSpend(0.1f))
                {
                    ParryRule.BeginHeavy(ref _parryState);
                    SetFeedback("Heavy Parry [B+LB] (D-83)");
                }
                else
                {
                    // D-65: Light LB parry is always free and allowed even when exhausted.
                    ParryRule.BeginLight(ref _parryState);
                    SetFeedback("Light Parry [LB] (Free)");
                }
            }
            else if (input.IronPressed && _parryState.WindowActive)
            {
                if (ParryRule.TryUpgradeToHeavy(ref _parryState, _energy.CanSpend(0.1f)))
                {
                    SetFeedback("Upgraded → Heavy Parry [B+LB]");
                }
            }

            if (input.AttackPressed && !_parryState.IsWhiffLocked && _attackCooldown <= 0.0f)
            {
                PerformWhipAttack(input.Move);
            }

            if (input.DashPressed && !_parryState.IsWhiffLocked)
            {
                TryStartDash(input);
            }

            UpdateTetherState(input);
            StepSimulation(input, dt);
        }

        private void StepSimulation(in InputSnapshot input, float dt)
        {
            ParryRule.Tick(ref _parryState, dt);

            _isGrounded = CheckGrounded();
            if (_isGrounded) _coyoteTimer = EevoConfig.CoyoteTime;
            else _coyoteTimer = Mathf.Max(0.0f, _coyoteTimer - dt);

            Vector2 vel = new Vector2(_rb.linearVelocity.x, _rb.linearVelocity.y);

            if (_knockbackTimer > 0.0f)
            {
                _knockbackTimer = Mathf.Max(0.0f, _knockbackTimer - dt);
                vel = _knockbackVel;
                _rb.linearVelocity = new Vector3(vel.x, vel.y, 0.0f);
                TickEnergyRegen(dt, false, false);
                return;
            }

            // D-103: Entering Iron Ball while running preserves horizontal slide momentum.
            bool wantsIron = input.IronHeld && (!_energy.IsExhausted || _energy.InPowerZone);
            _holdingIronBall = wantsIron;
            if (_holdingIronBall)
            {
                _energy.TrySpend(EevoConfig.IronDrainPerSec * dt);
                if (_energy.IsExhausted && !_energy.InPowerZone)
                {
                    _holdingIronBall = false;
                }
            }

            if (_dashTimer > 0.0f)
            {
                _dashTimer = Mathf.Max(0.0f, _dashTimer - dt);
                float drainRate = _holdingIronBall ? EevoConfig.IronJetContinuousDrainPerSec : EevoConfig.JetContinuousDrainPerSec;
                if (input.DashHeld && _energy.TrySpend(drainRate * dt))
                {
                    _dashTimer = Mathf.Max(_dashTimer, 0.04f);
                }

                float dashSpd = _energy.InPowerZone || input.DashHeld ? EevoConfig.JetSpeed : EevoConfig.DashSpeed;
                vel = _dashDir * dashSpd;
                _rb.linearVelocity = new Vector3(vel.x, vel.y, 0.0f);
                TickEnergyRegen(dt, false, true);
                return;
            }

            if (_activeAnchor != null)
            {
                // D-96: Straight damped harmonic pull toward anchor center with ZERO upward pop-up.
                if (!_energy.TrySpend(EevoConfig.GrapplePullDrainPerSec * dt))
                {
                    _activeAnchor = null;
                    SetFeedback("Grapple released (Energy exhausted)");
                }
                else
                {
                    NumVec2 nextVel;
                    GrappleSpring.Step(
                        new NumVec2(transform.position.x, transform.position.y),
                        new NumVec2(vel.x, vel.y),
                        new NumVec2(_activeAnchor.AnchorPosition.x, _activeAnchor.AnchorPosition.y),
                        dt,
                        out nextVel);
                    vel = new Vector2(nextVel.X, nextVel.Y);
                    _rb.linearVelocity = new Vector3(vel.x, vel.y, 0.0f);
                    TickEnergyRegen(dt, false, true);
                    return;
                }
            }

            if (_isMagnetClamped)
            {
                Vector2 tangent = new Vector2(-_magnetNormal.y, _magnetNormal.x);
                float moveAlong = Vector2.Dot(input.Move, tangent);
                if (Mathf.Abs(moveAlong) > 0.1f && _energy.TrySpend(EevoConfig.MagnetMoveDrainPerSec * dt))
                {
                    vel = tangent * (moveAlong * EevoConfig.MagnetMoveSpeed);
                }
                else
                {
                    vel = Vector2.zero;
                }

                _rb.linearVelocity = new Vector3(vel.x, vel.y, 0.0f);
                TickEnergyRegen(dt, vel.sqrMagnitude < 0.02f, Mathf.Abs(moveAlong) > 0.1f);
                return;
            }

            if (_currentEnv.IsZeroG)
            {
                StepZeroGravity(input, ref vel, dt);
            }
            else
            {
                StepStandardGravity(input, ref vel, dt);
            }

            _rb.linearVelocity = new Vector3(vel.x, vel.y, 0.0f);
            bool stationary = (_isGrounded || _currentEnv.IsZeroG) && vel.magnitude < 0.18f;
            TickEnergyRegen(dt, stationary, _holdingIronBall || _isGliding || _parryState.WindowActive);
        }

        private void StepZeroGravity(in InputSnapshot input, ref Vector2 vel, float dt)
        {
            _isGliding = false;

            // D-76 / D-92b: Direction input ONLY rotates aim direction, never pushes velocity directly.
            NumVec2 aim = ZeroGravityPhysics.StepAim(
                new NumVec2(_zeroGAimDir.x, _zeroGAimDir.y),
                new NumVec2(input.Move.x, input.Move.y),
                dt);
            _zeroGAimDir = new Vector2(aim.X, aim.Y);

            if (input.JumpPressed && !_parryState.IsWhiffLocked)
            {
                if (_energy.CanSpend(EevoConfig.JellyCost))
                {
                    NumVec2 nextVel;
                    if (ZeroGravityPhysics.TryJellyImpulse(new NumVec2(vel.x, vel.y), aim, _currentEnv.InVacuum, out nextVel))
                    {
                        _energy.TrySpend(EevoConfig.JellyCost);
                        vel = new Vector2(nextVel.X, nextVel.Y);
                        SetFeedback("0.0g Jelly Impulse along aim");
                    }
                    else
                    {
                        SetFeedback("VACUUM: Jelly ineffective — use RB Jet! (D-79)");
                    }
                }
            }

            bool brake = input.JumpHeld && !_currentEnv.InVacuum;
            NumVec2 stepped = ZeroGravityPhysics.StepVelocity(
                new NumVec2(vel.x, vel.y),
                _currentEnv.WindVec,
                _currentEnv.InVacuum,
                brake,
                dt);
            vel = new Vector2(stepped.X, stepped.Y);
            _isGliding = brake;
        }

        private void StepStandardGravity(in InputSnapshot input, ref Vector2 vel, float dt)
        {
            float gravMag = _currentEnv.GravityG * EevoConfig.DefaultGravity;
            if (_holdingIronBall) gravMag *= EevoConfig.IronFallMultiplier;

            Vector2 down = -new Vector2(_gravityUp.x, _gravityUp.y);
            vel += down * (gravMag * dt);
            vel += new Vector2(_currentEnv.WindVec.X, _currentEnv.WindVec.Y) * dt;

            if (!_holdingIronBall && !_parryState.IsWhiffLocked)
            {
                float targetVx = input.Move.x * EevoConfig.RunSpeed;
                float accel = _isGrounded
                    ? (Mathf.Abs(targetVx) > 0.1f ? EevoConfig.GroundAccel : EevoConfig.GroundDecel)
                    : (Mathf.Abs(targetVx) > 0.1f ? EevoConfig.AirAccel : EevoConfig.AirDecel);
                vel.x = Mathf.MoveTowards(vel.x, targetVx, accel * dt);

                if (_jumpBufferTimer > 0.0f && _coyoteTimer > 0.0f)
                {
                    vel.y = EevoConfig.JumpSpeed;
                    _jumpBufferTimer = 0.0f;
                    _coyoteTimer = 0.0f;
                    _isGrounded = false;
                }
            }
            else if (_holdingIronBall && _isGrounded)
            {
                // Preserve slide momentum gently rather than snapping velocity to zero (D-103).
                vel.x = Mathf.MoveTowards(vel.x, 0.0f, 3.2f * dt);
            }

            // Glide only works in pressurized air (D-15/D-26).
            bool wantsGlide = input.JumpHeld && !_isGrounded && !_holdingIronBall && vel.y < -0.2f && !_currentEnv.InVacuum;
            if (wantsGlide && _energy.TrySpend(EevoConfig.GlideDrainPerSec * dt))
            {
                _isGliding = true;
                if (vel.y < -EevoConfig.GlideMaxFallSpeed) vel.y = -EevoConfig.GlideMaxFallSpeed;
            }
            else
            {
                _isGliding = false;
            }
        }

        private void TickEnergyRegen(float dt, bool stationary, bool holdingSkill)
        {
            _energy.Tick(dt, stationary, holdingSkill);
        }

        private void UpdateTetherState(in InputSnapshot input)
        {
            if (!input.TetherHeld)
            {
                if (_activeAnchor != null)
                {
                    Vector2 curVel = new Vector2(_rb.linearVelocity.x, _rb.linearVelocity.y);
                    NumVec2 rel = GrappleSpring.ComputeReleaseVelocity(new NumVec2(curVel.x, curVel.y), false);
                    _rb.linearVelocity = new Vector3(rel.X, rel.Y, 0.0f);
                    _activeAnchor = null;
                }
                _isMagnetClamped = false;
                return;
            }

            if (_activeAnchor != null)
            {
                if (input.JumpPressed)
                {
                    Vector2 curVel = new Vector2(_rb.linearVelocity.x, _rb.linearVelocity.y);
                    NumVec2 rel = GrappleSpring.ComputeReleaseVelocity(new NumVec2(curVel.x, curVel.y), true);
                    _rb.linearVelocity = new Vector3(rel.X, rel.Y, 0.0f);
                    _activeAnchor = null;
                    _jumpBufferTimer = 0.0f;
                    SetFeedback("Grapple Jump Launch [A]");
                }
                return;
            }

            if (_isMagnetClamped)
            {
                if (!TryFindMagneticSurface(out Vector2 norm))
                {
                    _isMagnetClamped = false;
                }
                else
                {
                    _magnetNormal = norm;
                }
                return;
            }

            if (TryFindMagneticSurface(out Vector2 foundNormal))
            {
                _isMagnetClamped = true;
                _magnetNormal = foundNormal;
                SetFeedback("Magnetic Rail Clamped [RT/U]");
                return;
            }

            if (_bestRing != null && _energy.CanSpend(1.0f))
            {
                _activeAnchor = _bestRing;
                SetFeedback("Grapple Spring Latched [D-96]");
            }
        }

        private bool TryFindMagneticSurface(out Vector2 surfaceNormal)
        {
            surfaceNormal = Vector2.down;
            Vector3[] dirs = { Vector3.up, Vector3.right, Vector3.left, Vector3.down };
            for (int i = 0; i < dirs.Length; i++)
            {
                if (Physics.Raycast(transform.position, dirs[i], out RaycastHit hit, EevoConfig.MagnetDetectDistance + 0.35f))
                {
                    var ws = hit.collider.GetComponentInParent<WorldSurface>();
                    if (ws != null && ws.SurfaceType == SurfaceType.Magnetic && !ws.IsBroken)
                    {
                        surfaceNormal = new Vector2(hit.normal.x, hit.normal.y).normalized;
                        return true;
                    }
                }
            }
            return false;
        }

        private void TryStartDash(in InputSnapshot input)
        {
            if (!_energy.TrySpend(EevoConfig.DashCost))
            {
                SetFeedback("Insufficient energy for Dash [RB]");
                return;
            }

            Vector2 dir = _currentEnv.IsZeroG ? _zeroGAimDir : input.Move;
            if (dir.sqrMagnitude < 0.05f) dir = new Vector2(_facingSign, 0.0f);
            _dashDir = dir.normalized;
            _dashTimer = EevoConfig.DashDuration;
            _activeAnchor = null;
            _isMagnetClamped = false;
        }

        private void PerformWhipAttack(Vector2 moveInput)
        {
            _attackCooldown = EevoConfig.AttackCooldown;
            Vector2 attackDir = moveInput.sqrMagnitude > 0.1f ? moveInput.normalized : new Vector2(_facingSign, 0.0f);
            Vector3 center = transform.position + new Vector3(attackDir.x * 1.15f, attackDir.y * 1.15f, 0.0f);

            Collider[] hits = Physics.OverlapSphere(center, 0.9f);
            bool hitDownward = false;
            for (int i = 0; i < hits.Length; i++)
            {
                if (hits[i] == null || hits[i].gameObject == gameObject) continue;
                var ws = hits[i].GetComponentInParent<WorldSurface>();
                if (ws != null)
                {
                    if (ws.SurfaceType == SurfaceType.Brittle) ws.TryBreak();
                    if (attackDir.y < -0.5f && !_isGrounded) hitDownward = true;
                }
            }

            if (hitDownward)
            {
                Vector3 v = _rb.linearVelocity;
                v.y = EevoConfig.AttackPogoSpeed;
                _rb.linearVelocity = v;
            }
        }

        private void TryTriggerUltimate()
        {
            if (!_energy.TryConsumeOverchargeSlot())
            {
                SetFeedback("No Overcharge slot! Parry to gain 1 [D-54]");
                return;
            }

            _ultimateFlashTimer = 0.55f;
            Collider[] nearby = Physics.OverlapSphere(transform.position, 6.5f);
            for (int i = 0; i < nearby.Length; i++)
            {
                if (nearby[i] == null) continue;
                var proj = nearby[i].GetComponent<EnemyProjectile>();
                if (proj != null && !proj.IsReflectedByPlayer) Destroy(proj.gameObject);
                var wave = nearby[i].GetComponent<BossGroundWave>();
                if (wave != null) Destroy(wave.gameObject);
            }
            SetFeedback("Overcharge Ultimate Burst [LT/Q]!");
        }

        private void TickSwallowTimeStop(in InputSnapshot input, float unscaledDt)
        {
            if (input.Move.sqrMagnitude > 0.06f)
            {
                _swallowDir = input.Move.normalized;
            }

            _swallowTimer -= unscaledDt;
            if (_swallowTimer <= 0.0f || input.AttackPressed)
            {
                FireSwallowedProjectile();
            }
        }

        private void FireSwallowedProjectile()
        {
            _swallowActive = false;
            RestoreTimeScaleSafely();

            Vector2 dir = _swallowDir.sqrMagnitude > 0.05f ? _swallowDir.normalized : new Vector2(_facingSign, 0.0f);
            var go = GameObject.CreatePrimitive(PrimitiveType.Sphere);
            go.name = "ReflectedSwallowBolt";
            go.transform.position = transform.position + new Vector3(dir.x * 0.9f, dir.y * 0.9f, 0.0f);
            go.transform.localScale = Vector3.one * 0.65f;
            var r = go.GetComponent<Renderer>();
            if (r != null && _sharedReflectedMat != null) r.sharedMaterial = _sharedReflectedMat;

            var proj = go.AddComponent<EnemyProjectile>();
            proj.Launch(dir * EevoConfig.SwallowSpitSpeed, reflectedByPlayer: true, lifetimeSeconds: 4.5f);
            SetFeedback("Swallowed bolt launched! (Breaks BRITTLE)");
        }

        private void RestoreTimeScaleSafely()
        {
            if (Mathf.Abs(Time.timeScale - 1.0f) > 0.001f)
            {
                Time.timeScale = 1.0f;
            }
        }

        private void OnCollisionEnter(Collision collision) => HandleSurfaceCollision(collision);
        private void OnCollisionStay(Collision collision) => HandleSurfaceCollision(collision);

        private void HandleSurfaceCollision(Collision collision)
        {
            var ws = collision.collider != null ? collision.collider.GetComponentInParent<WorldSurface>() : null;
            if (ws == null || ws.IsBroken) return;

            Vector3 relVel = collision.relativeVelocity;
            Vector3 normal = collision.contactCount > 0 ? collision.GetContact(0).normal : Vector3.up;
            float normalSpeed = Mathf.Abs(Vector3.Dot(relVel, normal));

            if (ws.SurfaceType == SurfaceType.Brittle)
            {
                if (_holdingIronBall || _dashTimer > 0.0f)
                {
                    ws.TryBreak();
                    SetFeedback("BRITTLE wall shattered!");
                }
                return;
            }

            if (ws.SurfaceType == SurfaceType.OrangeBounce)
            {
                if (_orangeBounceCooldown > 0.0f) return;
                // D-71: Only bounce when holding Iron Ball AND moving with real velocity.
                bool fastEnough = normalSpeed >= EevoConfig.OrangeBounceMinNormalSpeed || relVel.magnitude >= EevoConfig.PlayerBounceMinSpeed;
                if (_holdingIronBall && fastEnough)
                {
                    _orangeBounceCooldown = 0.08f;
                    Vector2 inVel = new Vector2(_rb.linearVelocity.x, _rb.linearVelocity.y);
                    Vector2 n = ws.NormalHint.sqrMagnitude > 0.1f ? ws.NormalHint.normalized : new Vector2(normal.x, normal.y).normalized;
                    Vector2 refl = Vector2.Reflect(inVel.sqrMagnitude > 0.1f ? inVel : -n * ws.BounceSpeed, n).normalized;
                    float spd = ws.BounceSpeed;
                    if (_parryState.WindowActive)
                    {
                        spd *= 1.25f;
                        _energy.AddNormal(35.0f);
                        ParryRule.NotifySuccess(ref _parryState);
                        SetFeedback("Orange Bounce + LB Timed Boost! (D-63)");
                    }
                    _rb.linearVelocity = new Vector3(refl.x * spd, refl.y * spd, 0.0f);
                }
                return;
            }

            if (ws.SurfaceType == SurfaceType.HazardBounce)
            {
                if (_parryState.WindowActive)
                {
                    ParryRule.NotifySuccess(ref _parryState);
                    _energy.GrantFullAndOvercharge(1);
                    Vector2 n = new Vector2(normal.x, normal.y).normalized;
                    _rb.linearVelocity = new Vector3(n.x * (ws.BounceSpeed * 1.3f), n.y * (ws.BounceSpeed * 1.3f), 0.0f);
                    SetFeedback("HAZARD_BOUNCE Parried! Full + Overcharge (D-63)");
                }
                else
                {
                    ApplyHpDamage(1, "HAZARD_BOUNCE missed LB parry!");
                    Vector2 n = new Vector2(normal.x, normal.y).normalized;
                    _knockbackVel = n * 10.5f;
                    _knockbackTimer = 0.22f;
                }
            }
        }

        private void OnTriggerEnter(Collider other)
        {
            if (other == null) return;

            var proj = other.GetComponent<EnemyProjectile>();
            if (proj != null && !proj.IsReflectedByPlayer)
            {
                EvaluateIncomingThreat(proj.Threat, proj.transform.position, proj);
                return;
            }

            var wave = other.GetComponent<BossGroundWave>();
            if (wave != null)
            {
                EvaluateIncomingThreat(wave.Threat, wave.transform.position, null);
                Destroy(wave.gameObject);
            }
        }

        private void EvaluateIncomingThreat(ThreatKind threat, Vector3 sourcePos, EnemyProjectile projectile)
        {
            var input = new ParryInput(
                _parryState.ActiveTier,
                _parryState.WindowActive,
                _parryState.ActiveTier != ParryTier.None || _holdingIronBall,
                _energy.NormalEnergy > 0.0f || _energy.OverchargeSlotCount > 0 || _energy.InPowerZone,
                _energy.IsExhausted);

            ParryDecision decision = ParryRule.EvaluateIncoming(in input, threat);

            if (decision.TriggersZeroRecovery)
            {
                ParryRule.NotifySuccess(ref _parryState);
            }

            if (decision.GrantsFullEnergyAndOvercharge)
            {
                _energy.GrantFullAndOvercharge(1);
            }

            switch (decision.Outcome)
            {
                case ParryOutcome.SwallowCapture:
                    if (projectile != null) Destroy(projectile.gameObject);
                    _swallowActive = true;
                    _swallowTimer = EevoConfig.SwallowAimDuration;
                    _swallowDir = new Vector2(_facingSign, 0.0f);
                    Time.timeScale = 0.0f;
                    SetFeedback("Swallowed! Aim & release (D-60 real-time pause)");
                    break;

                case ParryOutcome.HeavyDeflect:
                    if (projectile != null)
                    {
                        Vector2 backDir = (new Vector2(projectile.transform.position.x - transform.position.x, 0.25f)).normalized;
                        projectile.Deflect(backDir * 16.0f);
                        SetFeedback("Heavy B+LB deflected bolt (NO swallow per D-87)");
                    }
                    else
                    {
                        SetFeedback("Heavy B+LB deflected Red Laser! Full + Overcharge (D-83)");
                    }
                    break;

                case ParryOutcome.PerfectParry:
                    SetFeedback("Perfect Parry! Zero recovery + Overcharge (D-70)");
                    break;

                case ParryOutcome.GuardDrainEnergy:
                    bool survived = _energy.ApplyGuardDrainRatio(decision.DrainRatioOfMax);
                    float dirSign = transform.position.x <= sourcePos.x ? -1.0f : 1.0f;
                    if (decision.KnockbackDuration > 0.0f)
                    {
                        _knockbackVel = new Vector2(dirSign * decision.KnockbackSpeed, 3.0f);
                        _knockbackTimer = decision.KnockbackDuration;
                    }
                    if (!survived) ApplyHpDamage(1, $"Guard broke! {decision.HintTag}");
                    else SetFeedback($"Blocked (energy drained) {decision.HintTag}");
                    if (projectile != null) Destroy(projectile.gameObject);
                    break;

                case ParryOutcome.GuardBreakDamageHp:
                    ApplyHpDamage(1, $"Guard broken (no energy)! {decision.HintTag}");
                    if (projectile != null) Destroy(projectile.gameObject);
                    break;

                case ParryOutcome.HitUnparryable:
                    string msg = threat == ThreatKind.BossGroundWave
                        ? "Ground Wave UNPARRYABLE (D-87) — Jump over!"
                        : "Hit!";
                    ApplyHpDamage(1, msg);
                    if (projectile != null) Destroy(projectile.gameObject);
                    break;
            }
        }

        private void ApplyHpDamage(int amount, string reason)
        {
            if (_hurtInvulnTimer > 0.0f) return;
            _hurtInvulnTimer = 0.65f;
            _hp = Mathf.Max(0, _hp - amount);
            SetFeedback(reason);
            if (_hp <= 0)
            {
                Respawn();
            }
        }

        private bool CheckGrounded()
        {
            if (_currentEnv.IsZeroG) return false;
            float castDist = _capsule != null ? (_capsule.height * 0.5f - _capsule.radius + 0.14f) : 0.35f;
            float radius = _capsule != null ? _capsule.radius * 0.85f : 0.28f;
            return Physics.SphereCast(transform.position, radius, -_gravityUp, out _, castDist, ~0, QueryTriggerInteraction.Ignore);
        }

        private void UpdateGrappleHighlight(Vector2 moveInput)
        {
            GrappleAnchorRing best = null;
            float bestScore = float.MaxValue;
            var rings = GrappleAnchorRing.ActiveRings;

            for (int i = 0; i < rings.Count; i++)
            {
                var ring = rings[i];
                if (ring == null) continue;
                Vector2 delta = new Vector2(ring.AnchorPosition.x - transform.position.x, ring.AnchorPosition.y - transform.position.y);
                float dist = delta.magnitude;
                if (dist > EevoConfig.GrappleRange) continue;

                float bias = moveInput.sqrMagnitude > 0.1f ? (1.0f - Vector2.Dot(delta.normalized, moveInput.normalized)) * 2.5f : 0.0f;
                float score = dist + bias;
                if (score < bestScore)
                {
                    bestScore = score;
                    best = ring;
                }
            }

            if (_bestRing != best)
            {
                if (_bestRing != null) _bestRing.SetTargeted(false);
                _bestRing = best;
                if (_bestRing != null) _bestRing.SetTargeted(true);
            }
        }

        private void InitScarf()
        {
            _scarfPoints = new Vector3[ScarfPointCount];
            for (int i = 0; i < ScarfPointCount; i++)
            {
                _scarfPoints[i] = transform.position + Vector3.left * (i * 0.18f);
            }
            if (_scarfLine != null)
            {
                _scarfLine.useWorldSpace = true;
                _scarfLine.positionCount = ScarfPointCount;
                _scarfLine.SetPositions(_scarfPoints);
            }
        }

        private void UpdateVisuals(float dt)
        {
            if (_bodyRoot != null)
            {
                if (_currentEnv.IsZeroG)
                {
                    float angle = Mathf.Atan2(_zeroGAimDir.y, _zeroGAimDir.x) * Mathf.Rad2Deg - 90.0f;
                    _bodyRoot.localRotation = Quaternion.Euler(0.0f, 0.0f, angle);
                }
                else
                {
                    _bodyRoot.localRotation = Quaternion.Euler(0.0f, 0.0f, _parryState.IsWhiffLocked ? -16.0f * _facingSign : 0.0f);
                }
            }

            // D-59: Iron ball mesh is ONLY displayed when holding B/F, never on pure LB tuck/parry.
            if (_ironBallVisual != null)
            {
                _ironBallVisual.SetActive(_holdingIronBall);
                if (_holdingIronBall)
                {
                    _ironRollAngleDeg -= _rb.linearVelocity.x * dt * 115.0f;
                    _ironBallVisual.transform.localRotation = Quaternion.Euler(0.0f, 0.0f, _ironRollAngleDeg);
                }
            }

            // D-53: Porcelain bell head stays upright atop the black iron ball.
            if (_bellHead != null)
            {
                Vector3 localPos = _holdingIronBall ? new Vector3(0.0f, 0.42f, 0.0f) : new Vector3(0.0f, 0.16f, 0.0f);
                _bellHead.localPosition = localPos;
                _bellHead.localRotation = Quaternion.identity;
            }

            if (_pendulumEye != null)
            {
                float swing = _currentEnv.IsZeroG ? 0.0f : Mathf.Clamp(-_rb.linearVelocity.x * 2.2f, -20.0f, 20.0f);
                _pendulumEye.localRotation = Quaternion.Euler(0.0f, 0.0f, swing);
            }

            if (_umbrellaWingsVisual != null)
            {
                _umbrellaWingsVisual.SetActive(_isGliding);
            }

            if (_ankleRingsVisual != null)
            {
                _ankleRingsVisual.SetActive(!_holdingIronBall);
            }

            if (_parryGlowVisual != null)
            {
                bool showGlow = _parryState.WindowActive || _chimeFlashTimer > 0.0f || _ultimateFlashTimer > 0.0f;
                _parryGlowVisual.SetActive(showGlow);
                if (showGlow)
                {
                    float scale = _ultimateFlashTimer > 0.0f ? 4.2f : (_parryState.ActiveTier == ParryTier.Heavy ? 1.85f : 1.45f);
                    _parryGlowVisual.transform.localScale = Vector3.one * scale;
                    if (_parryGlowRenderer != null && _parryMpb != null)
                    {
                        Color glowCol = _ultimateFlashTimer > 0.0f
                            ? new Color(1.0f, 0.72f, 0.20f, 0.85f)
                            : (_parryState.ActiveTier == ParryTier.Heavy
                                ? new Color(1.0f, 0.56f, 0.12f, 0.90f)
                                : new Color(1.0f, 0.92f, 0.48f, 0.85f));
                        _parryGlowRenderer.GetPropertyBlock(_parryMpb);
                        _parryMpb.SetColor("_BaseColor", glowCol);
                        _parryMpb.SetColor("_Color", glowCol);
                        _parryGlowRenderer.SetPropertyBlock(_parryMpb);
                    }
                }
            }

            UpdateScarfLine(dt);
            UpdateSwallowArrow();
        }

        private void UpdateScarfLine(float dt)
        {
            if (_scarfLine == null || _scarfPoints == null) return;

            if (_activeAnchor != null)
            {
                _scarfLine.positionCount = 2;
                _scarfLine.SetPosition(0, transform.position + Vector3.up * 0.25f);
                _scarfLine.SetPosition(1, _activeAnchor.AnchorPosition);
                return;
            }

            _scarfLine.positionCount = ScarfPointCount;
            _scarfPoints[0] = transform.position + new Vector3(-_facingSign * 0.1f, 0.25f, 0.0f);
            float followLerp = 1.0f - Mathf.Exp(-18.0f * Mathf.Max(0.001f, dt));
            for (int i = 1; i < ScarfPointCount; i++)
            {
                Vector3 target = _scarfPoints[i - 1] + new Vector3(-_facingSign * 0.22f, Mathf.Sin(Time.unscaledTime * 5.0f + i) * 0.05f, 0.0f);
                _scarfPoints[i] = Vector3.Lerp(_scarfPoints[i], target, followLerp);
            }
            _scarfLine.SetPositions(_scarfPoints);
        }

        private void UpdateSwallowArrow()
        {
            if (_swallowArrowLine == null) return;
            if (!_swallowActive)
            {
                _swallowArrowLine.enabled = false;
                return;
            }

            _swallowArrowLine.enabled = true;
            _swallowArrowLine.positionCount = 2;
            float ratio = Mathf.Clamp01(_swallowTimer / EevoConfig.SwallowAimDuration);
            float len = Mathf.Lerp(0.4f, 4.4f, ratio);
            Vector3 start = transform.position;
            Vector3 end = start + new Vector3(_swallowDir.x * len, _swallowDir.y * len, -0.2f);
            _swallowArrowLine.SetPosition(0, start);
            _swallowArrowLine.SetPosition(1, end);
        }

        private void SetFeedback(string message)
        {
            _lastFeedback = message;
            _feedbackTimer = 3.0f;
        }

        private InputSnapshot ReadInput()
        {
            var snap = new InputSnapshot();
            var kb = Keyboard.current;
            var gp = Gamepad.current;

            Vector2 move = Vector2.zero;
            if (kb != null)
            {
                if (kb.aKey.isPressed || kb.leftArrowKey.isPressed) move.x -= 1.0f;
                if (kb.dKey.isPressed || kb.rightArrowKey.isPressed) move.x += 1.0f;
                if (kb.sKey.isPressed || kb.downArrowKey.isPressed) move.y -= 1.0f;
                if (kb.wKey.isPressed || kb.upArrowKey.isPressed) move.y += 1.0f;

                snap.JumpHeld |= kb.spaceKey.isPressed;
                snap.JumpPressed |= kb.spaceKey.wasPressedThisFrame;
                snap.IronHeld |= kb.fKey.isPressed;
                snap.IronPressed |= kb.fKey.wasPressedThisFrame;
                snap.ParryPressed |= kb.lKey.wasPressedThisFrame;
                snap.DashHeld |= kb.leftShiftKey.isPressed;
                snap.DashPressed |= kb.leftShiftKey.wasPressedThisFrame;
                snap.AttackPressed |= kb.jKey.wasPressedThisFrame;
                snap.TetherHeld |= kb.uKey.isPressed;
                snap.ChimePressed |= kb.kKey.wasPressedThisFrame;
                snap.UltimatePressed |= kb.qKey.wasPressedThisFrame;
            }

            if (gp != null)
            {
                Vector2 stick = gp.leftStick.ReadValue();
                Vector2 dpad = gp.dpad.ReadValue();
                if (stick.sqrMagnitude > move.sqrMagnitude) move = stick;
                if (dpad.sqrMagnitude > move.sqrMagnitude) move = dpad;

                snap.JumpHeld |= gp.buttonSouth.isPressed;
                snap.JumpPressed |= gp.buttonSouth.wasPressedThisFrame;
                snap.IronHeld |= gp.buttonEast.isPressed;
                snap.IronPressed |= gp.buttonEast.wasPressedThisFrame;
                snap.ParryPressed |= gp.leftShoulder.wasPressedThisFrame;
                snap.DashHeld |= gp.rightShoulder.isPressed;
                snap.DashPressed |= gp.rightShoulder.wasPressedThisFrame;
                snap.AttackPressed |= gp.buttonWest.wasPressedThisFrame;
                snap.ChimePressed |= gp.buttonNorth.wasPressedThisFrame;

                bool rtHeld = gp.rightTrigger.ReadValue() > 0.4f;
                bool ltHeld = gp.leftTrigger.ReadValue() > 0.4f;
                snap.TetherHeld |= rtHeld;
                snap.UltimatePressed |= ltHeld && !_prevLtHeld;
                _prevLtHeld = ltHeld;
            }
            else
            {
                _prevLtHeld = false;
            }

            snap.Move = move.sqrMagnitude > 1.0f ? move.normalized : move;
            return snap;
        }
    }
}
