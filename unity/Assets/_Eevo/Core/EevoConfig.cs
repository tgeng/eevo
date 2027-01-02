using System;
using System.Numerics;

namespace Eevo.Core
{
    /// <summary>
    /// Single source of truth for gameplay tuning, scale ratios, and combat timings
    /// mirrored from locked eevo decisions (D-35/36, D-54/56, D-65/70, D-79/83/85/87, D-92b/96/100).
    /// </summary>
    public static class EevoConfig
    {
        // D-100: World scale convention so physics precision stays crisp while keeping miniature-vs-human contrast.
        // 1 Unity unit ≈ 0.20 m (20 cm, one EEVO-03 height).
        public const float EevoHeightMeters = 0.20f;
        public const float WorldUnitsPerEevoHeight = 1.0f;
        public const float HumanStepHeightUnits = 1.0f;
        public const float HumanStepDepthUnits = 1.8f;
        public const float HumanRailingHeightUnits = 5.5f;
        public const float HumanHandwheelDiameterUnits = 3.2f;
        public const float HumanBenchHeightUnits = 2.25f;

        // Vitals & energy (D-30/35/36/54/78).
        public const int MaxHp = 5;
        public const float MaxNormalEnergy = 100.0f;
        public const float OverchargePerSlot = 100.0f;
        public const int DefaultOverchargeMaxSlots = 1;
        public const float BaseRegenDurationSeconds = 5.0f;
        public const float RegenDelayAfterSpendSeconds = 0.15f;

        // Standard movement & gravity (Ori-inspired crisp ground control).
        public const float DefaultGravity = 34.0f;
        public const float RunSpeed = 9.4f;
        public const float GroundAccel = 84.0f;
        public const float GroundDecel = 96.0f;
        public const float AirAccel = 56.0f;
        public const float AirDecel = 24.0f;
        public const float JumpSpeed = 14.8f;
        public const float CoyoteTime = 0.12f;
        public const float JumpBufferTime = 0.12f;

        // Abilities & D-56 high-drain dash/jet balance.
        public const float GlideMaxFallSpeed = 3.6f;
        public const float GlideDrainPerSec = 22.0f;
        public const float JellyBoost = 11.4f;
        public const float JellyCost = 18.0f;
        public const float TuckDrainPerSec = 0.0f;
        public const float IronDrainPerSec = 16.0f;
        public const float IronFallMultiplier = 1.95f;
        public const float IronBlockDrainRatio = 0.45f;

        public const float DashSpeed = 20.5f;
        public const float DashDuration = 0.16f;
        public const float DashCost = 38.0f;
        public const float JetSpeed = 24.0f;
        public const float JetDuration = 0.20f;
        public const float JetCost = 50.0f;
        public const float JetContinuousDrainPerSec = 210.0f;
        public const float IronJetContinuousDrainPerSec = 250.0f;

        // Magnetic ceiling/wall rail traversal (D-20/38/62).
        public const float MagnetMoveSpeed = 5.4f;
        public const float MagnetMoveDrainPerSec = 16.0f;
        public const float MagnetDetectDistance = 0.92f;

        // Bounce gating (D-71: stationary iron ball resting on pads never bounces unexpectedly).
        public const float PlayerBounceMinSpeed = 5.5f;
        public const float OrangeBounceMinNormalSpeed = 0.8f;

        // Two-tier parry & swallow time-stop (D-60/65/70/83/87).
        public const float LightParryWindow = 0.28f;
        public const float LightParryWhiffRecovery = 0.16f;
        public const float HeavyParryWindow = 0.28f;
        public const float HeavyParryWhiffRecovery = 0.24f;
        public const float HeavyUpgradeGrace = 0.12f;
        public const float HeavyUpgradeTotalCap = 0.32f;
        public const float LightVsHeavyDrainRatio = 0.40f;
        public const float LightVsHeavyKnockSpeed = 16.0f;
        public const float LightVsHeavyKnockTime = 0.25f;

        public const float SwallowAimDuration = 1.0f;
        public const float SwallowSpitSpeed = 17.5f;
        public const float AttackCooldown = 0.28f;
        public const float AttackPogoSpeed = 12.8f;

        // Zero-gravity aim & dual-state atmosphere (D-76/79/92b).
        public const float ZeroGAimTurnSpeed = 16.0f;
        public const float ZeroGAirCoastDecel = 2.4f;
        public const float ZeroGAirBrakeDecel = 28.0f;
        public const float ZeroGVacuumDrag = 0.0f;

        // Damped harmonic grapple tether (D-96).
        public const float GrappleRange = 8.8f;
        public const float GrappleSpringStiffness = 50.0f;
        public const float GrappleSpringDamping = 4.0f;
        public const float GrappleMaxAccel = 95.0f;
        public const float GrappleMaxSpeed = 24.0f;
        public const float GrapplePullDrainPerSec = 28.0f;
        public const float GrappleJumpPopSpeed = 13.8f;

        // D-85: Outage rooms keep at least 25% cool readable moonlight so navigation never goes pitch-black.
        public const float MinPowerOutageAmbientFactor = 0.25f;
    }

    /// <summary>
    /// Minimal engine-free math helpers kept in Core so unit tests run identically without UnityEngine.
    /// </summary>
    public static class EevoCoreMath
    {
        public static float Clamp(float value, float min, float max)
        {
            if (value < min) return min;
            if (value > max) return max;
            return value;
        }

        public static float Clamp01(float value) => Clamp(value, 0.0f, 1.0f);

        public static float MoveTowards(float current, float target, float maxDelta)
        {
            if (maxDelta <= 0.0f) return current;
            float diff = target - current;
            if (MathF.Abs(diff) <= maxDelta) return target;
            return current + MathF.Sign(diff) * maxDelta;
        }

        public static Vector2 SafeNormalize(Vector2 v, Vector2 fallback)
        {
            float lenSq = v.LengthSquared();
            if (lenSq <= 1e-8f) return fallback;
            return v / MathF.Sqrt(lenSq);
        }

        public static Vector2 ClampLength(Vector2 v, float maxLength)
        {
            if (maxLength <= 0.0f) return Vector2.Zero;
            float lenSq = v.LengthSquared();
            float maxSq = maxLength * maxLength;
            if (lenSq <= maxSq) return v;
            return v * (maxLength / MathF.Sqrt(lenSq));
        }

        /// <summary>
        /// Wraps an angle difference in radians to [-PI, PI] to prevent 360-degree snap flips.
        /// </summary>
        public static float WrapAngleRad(float radians)
        {
            const float twoPi = MathF.PI * 2.0f;
            float wrapped = (radians + MathF.PI) % twoPi;
            if (wrapped < 0.0f) wrapped += twoPi;
            return wrapped - MathF.PI;
        }
    }
}
