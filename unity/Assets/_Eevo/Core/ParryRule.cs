using System;

namespace Eevo.Core
{
    public enum ParryTier
    {
        None = 0,
        Light = 1,
        Heavy = 2
    }

    public enum ThreatKind
    {
        LightMelee = 0,
        SwallowableProjectile = 1,
        HeavyRedLaserAttack = 2,
        BossGroundWave = 3,
        Unparryable = 4
    }

    public enum ParryOutcome
    {
        PerfectParry = 0,
        SwallowCapture = 1,
        HeavyDeflect = 2,
        GuardDrainEnergy = 3,
        GuardBreakDamageHp = 4,
        HitUnparryable = 5
    }

    /// <summary>Snapshot passed into <see cref="ParryRule.EvaluateIncoming"/>.</summary>
    public readonly struct ParryInput
    {
        public readonly ParryTier Tier;
        public readonly bool WindowActive;
        public readonly bool HoldingGuard;
        public readonly bool HasEnergy;
        public readonly bool IsExhausted;

        public ParryInput(ParryTier tier, bool windowActive, bool holdingGuard, bool hasEnergy, bool isExhausted)
        {
            Tier = tier;
            WindowActive = windowActive;
            HoldingGuard = holdingGuard;
            HasEnergy = hasEnergy;
            IsExhausted = isExhausted;
        }
    }

    /// <summary>Pure outcome emitted by <see cref="ParryRule.EvaluateIncoming"/>.</summary>
    public readonly struct ParryDecision
    {
        public readonly ParryOutcome Outcome;
        public readonly float DrainRatioOfMax;
        public readonly bool GrantsFullEnergyAndOvercharge;
        public readonly bool EntersSwallowTimeStop;
        public readonly float KnockbackSpeed;
        public readonly float KnockbackDuration;
        public readonly bool TriggersZeroRecovery;
        public readonly string HintTag;

        public ParryDecision(
            ParryOutcome outcome,
            float drainRatioOfMax = 0.0f,
            bool grantsFullEnergyAndOvercharge = false,
            bool entersSwallowTimeStop = false,
            float knockbackSpeed = 0.0f,
            float knockbackDuration = 0.0f,
            bool triggersZeroRecovery = false,
            string hintTag = "")
        {
            Outcome = outcome;
            DrainRatioOfMax = drainRatioOfMax;
            GrantsFullEnergyAndOvercharge = grantsFullEnergyAndOvercharge;
            EntersSwallowTimeStop = entersSwallowTimeStop;
            KnockbackSpeed = knockbackSpeed;
            KnockbackDuration = knockbackDuration;
            TriggersZeroRecovery = triggersZeroRecovery;
            HintTag = hintTag;
        }
    }

    /// <summary>Mutable parry timing state maintained by the controller without Unity dependencies.</summary>
    public struct ParryState
    {
        public ParryTier ActiveTier;
        public float WindowTimer;
        public float WhiffRecoveryTimer;
        public float UpgradeGraceTimer;
        public float ElapsedInWindow;
        public bool SucceededThisPress;

        public bool WindowActive => WindowTimer > 0.0f && ActiveTier != ParryTier.None;
        public bool IsWhiffLocked => WhiffRecoveryTimer > 0.0f;
    }

    /// <summary>
    /// Pure two-tier parry decision engine enforcing D-60/65/70/83/87:
    /// - Light LB is free and usable while exhausted; only LB swallows projectiles.
    /// - Heavy B+LB deflects red-laser threats and shatters projectiles without swallowing.
    /// - Boss ground waves are strictly unparryable (jump only).
    /// - Perfect parry grants zero recovery; whiffing triggers a short recovery lock.
    /// </summary>
    public static class ParryRule
    {
        /// <summary>Starts a light LB parry window unless currently locked in whiff recovery.</summary>
        public static bool BeginLight(ref ParryState state)
        {
            if (state.IsWhiffLocked) return false;
            state.ActiveTier = ParryTier.Light;
            state.WindowTimer = EevoConfig.LightParryWindow;
            state.UpgradeGraceTimer = EevoConfig.HeavyUpgradeGrace;
            state.ElapsedInWindow = 0.0f;
            state.SucceededThisPress = false;
            return true;
        }

        /// <summary>Starts a heavy B+LB parry window unless currently locked in whiff recovery.</summary>
        public static bool BeginHeavy(ref ParryState state)
        {
            if (state.IsWhiffLocked) return false;
            state.ActiveTier = ParryTier.Heavy;
            state.WindowTimer = EevoConfig.HeavyParryWindow;
            state.UpgradeGraceTimer = 0.0f;
            state.ElapsedInWindow = 0.0f;
            state.SucceededThisPress = false;
            return true;
        }

        /// <summary>
        /// Upgrades an active light window to heavy if B is pressed within the grace window (D-65),
        /// capped at <see cref="EevoConfig.HeavyUpgradeTotalCap"/> so players cannot chain-extend immunity.
        /// </summary>
        public static bool TryUpgradeToHeavy(ref ParryState state, bool canAffordHeavy)
        {
            if (!canAffordHeavy) return false;
            if (state.ActiveTier != ParryTier.Light || !state.WindowActive) return false;
            if (state.UpgradeGraceTimer <= 0.0f) return false;

            float remainingCap = MathF.Max(0.0f, EevoConfig.HeavyUpgradeTotalCap - state.ElapsedInWindow);
            if (remainingCap <= 0.0f) return false;

            state.ActiveTier = ParryTier.Heavy;
            state.WindowTimer = MathF.Min(EevoConfig.HeavyParryWindow, remainingCap);
            state.UpgradeGraceTimer = 0.0f;
            return true;
        }

        /// <summary>Clears all window and whiff locks immediately upon a valid parry (D-70).</summary>
        public static void NotifySuccess(ref ParryState state)
        {
            state.SucceededThisPress = true;
            state.ActiveTier = ParryTier.None;
            state.WindowTimer = 0.0f;
            state.WhiffRecoveryTimer = 0.0f;
            state.UpgradeGraceTimer = 0.0f;
            state.ElapsedInWindow = 0.0f;
        }

        /// <summary>
        /// Advances parry window and whiff recovery timers. Expiring a window without success
        /// transitions cleanly into whiff recovery (0.16s light / 0.24s heavy).
        /// </summary>
        public static void Tick(ref ParryState state, float dt)
        {
            if (dt <= 0.0f) return;

            if (state.WhiffRecoveryTimer > 0.0f)
            {
                state.WhiffRecoveryTimer = MathF.Max(0.0f, state.WhiffRecoveryTimer - dt);
            }

            if (state.UpgradeGraceTimer > 0.0f)
            {
                state.UpgradeGraceTimer = MathF.Max(0.0f, state.UpgradeGraceTimer - dt);
            }

            if (state.WindowTimer <= 0.0f) return;

            state.ElapsedInWindow += dt;
            state.WindowTimer = MathF.Max(0.0f, state.WindowTimer - dt);

            if (state.WindowTimer <= 0.0f)
            {
                ParryTier expiredTier = state.ActiveTier;
                state.ActiveTier = ParryTier.None;
                state.UpgradeGraceTimer = 0.0f;

                if (!state.SucceededThisPress && expiredTier != ParryTier.None)
                {
                    state.WhiffRecoveryTimer = expiredTier == ParryTier.Heavy
                        ? EevoConfig.HeavyParryWhiffRecovery
                        : EevoConfig.LightParryWhiffRecovery;
                }

                state.ElapsedInWindow = 0.0f;
                state.SucceededThisPress = false;
            }
        }

        /// <summary>Evaluates an incoming attack or projectile against current parry state.</summary>
        public static ParryDecision EvaluateIncoming(in ParryInput input, ThreatKind threat)
        {
            // D-87: Ground waves and explicitly unparryable threats always bypass parry/swallow.
            if (threat == ThreatKind.BossGroundWave || threat == ThreatKind.Unparryable)
            {
                return new ParryDecision(ParryOutcome.HitUnparryable);
            }

            if (threat == ThreatKind.SwallowableProjectile)
            {
                if (input.WindowActive && input.Tier == ParryTier.Light)
                {
                    return new ParryDecision(
                        ParryOutcome.SwallowCapture,
                        grantsFullEnergyAndOvercharge: true,
                        entersSwallowTimeStop: true,
                        triggersZeroRecovery: true);
                }

                // D-87: Heavy parry deflects/shatters projectiles without capturing into D-60 time-stop.
                if (input.WindowActive && input.Tier == ParryTier.Heavy)
                {
                    return new ParryDecision(
                        ParryOutcome.HeavyDeflect,
                        grantsFullEnergyAndOvercharge: false,
                        entersSwallowTimeStop: false,
                        triggersZeroRecovery: true);
                }

                return EvaluateGuardOrHit(input);
            }

            if (threat == ThreatKind.LightMelee)
            {
                if (input.WindowActive && (input.Tier == ParryTier.Light || input.Tier == ParryTier.Heavy))
                {
                    return new ParryDecision(
                        ParryOutcome.PerfectParry,
                        grantsFullEnergyAndOvercharge: true,
                        triggersZeroRecovery: true);
                }

                return EvaluateGuardOrHit(input);
            }

            // ThreatKind.HeavyRedLaserAttack (D-83): requires heavy B+LB parry or high-mobility dodge.
            if (input.WindowActive && input.Tier == ParryTier.Heavy)
            {
                return new ParryDecision(
                    ParryOutcome.HeavyDeflect,
                    grantsFullEnergyAndOvercharge: true,
                    triggersZeroRecovery: true);
            }

            if (input.WindowActive && input.Tier == ParryTier.Light)
            {
                if (input.HasEnergy && !input.IsExhausted)
                {
                    return new ParryDecision(
                        ParryOutcome.GuardDrainEnergy,
                        drainRatioOfMax: EevoConfig.LightVsHeavyDrainRatio,
                        knockbackSpeed: EevoConfig.LightVsHeavyKnockSpeed,
                        knockbackDuration: EevoConfig.LightVsHeavyKnockTime,
                        hintTag: "[B+LB]");
                }

                return new ParryDecision(
                    ParryOutcome.GuardBreakDamageHp,
                    knockbackSpeed: EevoConfig.LightVsHeavyKnockSpeed,
                    knockbackDuration: EevoConfig.LightVsHeavyKnockTime,
                    hintTag: "[B+LB]");
            }

            return EvaluateGuardOrHit(input);
        }

        private static ParryDecision EvaluateGuardOrHit(in ParryInput input)
        {
            if (!input.HoldingGuard)
            {
                return new ParryDecision(ParryOutcome.HitUnparryable);
            }

            if (input.HasEnergy && !input.IsExhausted)
            {
                return new ParryDecision(
                    ParryOutcome.GuardDrainEnergy,
                    drainRatioOfMax: EevoConfig.IronBlockDrainRatio);
            }

            return new ParryDecision(ParryOutcome.GuardBreakDamageHp);
        }
    }
}
