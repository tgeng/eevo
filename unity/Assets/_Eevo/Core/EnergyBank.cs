using System;

namespace Eevo.Core
{
    /// <summary>
    /// Tracks normal energy, full-slot overcharge backup batteries (D-54),
    /// stationary percentage regeneration (D-35/D-36), exhausted unconditional recovery (D-78),
    /// and power-zone infinite normal energy without overcharge farming.
    /// </summary>
    public sealed class EnergyBank
    {
        private float _regenDelayTimer;

        public float MaxNormalEnergy { get; private set; }
        public float NormalEnergy { get; private set; }
        public int OverchargeMaxSlots { get; private set; }
        public float OverchargeEnergy { get; private set; }
        public float BaseRegenDuration { get; set; }
        public float RegenDurationMultiplier { get; set; }
        public bool InPowerZone { get; private set; }
        public bool IsExhausted { get; private set; }
        public bool IsRegenerating { get; private set; }

        /// <summary>Number of complete overcharge backup batteries currently stored.</summary>
        public int OverchargeSlotCount =>
            (int)MathF.Floor((OverchargeEnergy / EevoConfig.OverchargePerSlot) + 1e-4f);

        /// <summary>Normalized 0..1 ratio of the primary energy bar for UI rendering.</summary>
        public float NormalRatio =>
            MaxNormalEnergy > 0.0f ? EevoCoreMath.Clamp01(NormalEnergy / MaxNormalEnergy) : 0.0f;

        /// <summary>Seconds required to regenerate from 0% to 100% regardless of max capacity upgrade (D-36).</summary>
        public float EffectiveRegenDuration =>
            MathF.Max(0.25f, BaseRegenDuration * MathF.Max(0.05f, RegenDurationMultiplier));

        public EnergyBank(
            float maxNormalEnergy = EevoConfig.MaxNormalEnergy,
            int overchargeMaxSlots = EevoConfig.DefaultOverchargeMaxSlots,
            float baseRegenDuration = EevoConfig.BaseRegenDurationSeconds)
        {
            MaxNormalEnergy = MathF.Max(1.0f, maxNormalEnergy);
            NormalEnergy = MaxNormalEnergy;
            OverchargeMaxSlots = Math.Max(0, overchargeMaxSlots);
            OverchargeEnergy = 0.0f;
            BaseRegenDuration = MathF.Max(0.25f, baseRegenDuration);
            RegenDurationMultiplier = 1.0f;
        }

        /// <summary>
        /// Updates capacity while preserving proportional fill so mid-game upgrades feel consistent.
        /// </summary>
        public void SetMaxNormalEnergy(float newMax, bool refillToFull = false)
        {
            float clamped = MathF.Max(1.0f, newMax);
            float ratio = NormalRatio;
            MaxNormalEnergy = clamped;
            NormalEnergy = refillToFull ? clamped : clamped * ratio;
        }

        public void SetOverchargeMaxSlots(int maxSlots)
        {
            OverchargeMaxSlots = Math.Max(0, maxSlots);
            float cap = OverchargeMaxSlots * EevoConfig.OverchargePerSlot;
            if (OverchargeEnergy > cap) OverchargeEnergy = cap;
        }

        /// <summary>
        /// Power zones keep normal energy permanently topped up while never granting overcharge slots (D-30).
        /// </summary>
        public void SetInPowerZone(bool active)
        {
            InPowerZone = active;
            if (active)
            {
                NormalEnergy = MaxNormalEnergy;
                IsExhausted = false;
                IsRegenerating = false;
                _regenDelayTimer = 0.0f;
            }
        }

        public bool CanSpend(float amount, bool allowWhenExhausted = false)
        {
            if (amount <= 0.0f) return true;
            if (InPowerZone) return true;
            if (IsExhausted && !allowWhenExhausted) return false;
            return NormalEnergy > 0.0f || OverchargeSlotCount > 0;
        }

        /// <summary>
        /// Attempts to spend normal energy. When the normal bar hits zero, D-54 consumes one full
        /// overcharge slot to refill the normal bar to 100% rather than silently leaking partial charge.
        /// </summary>
        public bool TrySpend(float amount, bool allowWhenExhausted = false)
        {
            if (amount <= 0.0f) return true;

            if (InPowerZone)
            {
                NormalEnergy = MaxNormalEnergy;
                IsExhausted = false;
                return true;
            }

            if (IsExhausted && !allowWhenExhausted) return false;

            if (NormalEnergy <= 0.0f && OverchargeSlotCount <= 0)
            {
                IsExhausted = true;
                return false;
            }

            _regenDelayTimer = EevoConfig.RegenDelayAfterSpendSeconds;
            IsRegenerating = false;
            NormalEnergy -= amount;

            if (NormalEnergy <= 0.0f)
            {
                if (TryRefillFromOverchargeSlot())
                {
                    return true;
                }

                NormalEnergy = 0.0f;
                IsExhausted = true;
            }

            return true;
        }

        /// <summary>
        /// Applies a blocking penalty equal to a fraction of max normal energy (D-54 / D-65).
        /// Returns false if energy was already completely empty, signaling caller to deduct HP.
        /// </summary>
        public bool ApplyGuardDrainRatio(float ratioOfMax)
        {
            if (InPowerZone)
            {
                NormalEnergy = MaxNormalEnergy;
                return true;
            }

            if (IsExhausted || (NormalEnergy <= 0.0f && OverchargeSlotCount <= 0))
            {
                return false;
            }

            float drain = MaxNormalEnergy * EevoCoreMath.Clamp01(ratioOfMax);
            _regenDelayTimer = EevoConfig.RegenDelayAfterSpendSeconds;
            IsRegenerating = false;
            NormalEnergy -= drain;

            if (NormalEnergy <= 0.0f)
            {
                if (!TryRefillFromOverchargeSlot())
                {
                    NormalEnergy = 0.0f;
                    IsExhausted = true;
                }
            }

            return true;
        }

        /// <summary>Refills normal energy to 100%, clears exhaustion, and awards overcharge slots (D-54).</summary>
        public void GrantFullAndOvercharge(int slots = 1)
        {
            NormalEnergy = MaxNormalEnergy;
            IsExhausted = false;
            IsRegenerating = false;
            _regenDelayTimer = 0.0f;

            if (slots <= 0 || OverchargeMaxSlots <= 0) return;
            float maxOvercharge = OverchargeMaxSlots * EevoConfig.OverchargePerSlot;
            OverchargeEnergy = MathF.Min(maxOvercharge, OverchargeEnergy + slots * EevoConfig.OverchargePerSlot);
        }

        /// <summary>Restores normal energy without ever granting overcharge slots.</summary>
        public void AddNormal(float amount)
        {
            if (amount <= 0.0f) return;
            NormalEnergy = MathF.Min(MaxNormalEnergy, NormalEnergy + amount);
            if (IsExhausted && NormalEnergy >= MaxNormalEnergy - 1e-4f)
            {
                NormalEnergy = MaxNormalEnergy;
                IsExhausted = false;
            }
        }

        /// <summary>Consumes one full overcharge slot for LT ultimate skills (D-61/D-62).</summary>
        public bool TryConsumeOverchargeSlot()
        {
            if (OverchargeSlotCount <= 0) return false;
            OverchargeEnergy = MathF.Max(0.0f, OverchargeEnergy - EevoConfig.OverchargePerSlot);
            return true;
        }

        /// <summary>Full lossless reset used by R-key respawn (D-06).</summary>
        public void ResetFull(bool keepOvercharge = true)
        {
            NormalEnergy = MaxNormalEnergy;
            IsExhausted = false;
            IsRegenerating = false;
            _regenDelayTimer = 0.0f;
            if (!keepOvercharge) OverchargeEnergy = 0.0f;
        }

        /// <summary>
        /// Advances regeneration rules:
        /// - Power zones pin normal energy at 100%.
        /// - Exhaustion regenerates unconditionally even while moving or floating in 0.0g (D-78).
        /// - Otherwise regeneration requires being stationary and not holding active skills (D-35/D-36).
        /// </summary>
        public void Tick(float dt, bool isStationary, bool isActivelyHoldingSkill)
        {
            if (dt <= 0.0f) return;

            if (InPowerZone)
            {
                NormalEnergy = MaxNormalEnergy;
                IsExhausted = false;
                IsRegenerating = false;
                _regenDelayTimer = 0.0f;
                return;
            }

            if (_regenDelayTimer > 0.0f)
            {
                _regenDelayTimer = MathF.Max(0.0f, _regenDelayTimer - dt);
            }

            float regenRate = MaxNormalEnergy / EffectiveRegenDuration;

            if (IsExhausted)
            {
                IsRegenerating = true;
                NormalEnergy = MathF.Min(MaxNormalEnergy, NormalEnergy + regenRate * dt);
                if (NormalEnergy >= MaxNormalEnergy - 1e-4f)
                {
                    NormalEnergy = MaxNormalEnergy;
                    IsExhausted = false;
                    IsRegenerating = false;
                }
                return;
            }

            bool canRegen = isStationary && !isActivelyHoldingSkill && _regenDelayTimer <= 0.0f && NormalEnergy < MaxNormalEnergy;
            IsRegenerating = canRegen;
            if (canRegen)
            {
                NormalEnergy = MathF.Min(MaxNormalEnergy, NormalEnergy + regenRate * dt);
            }
        }

        private bool TryRefillFromOverchargeSlot()
        {
            if (OverchargeSlotCount <= 0) return false;
            OverchargeEnergy = MathF.Max(0.0f, OverchargeEnergy - EevoConfig.OverchargePerSlot);
            NormalEnergy = MaxNormalEnergy;
            IsExhausted = false;
            return true;
        }
    }
}
