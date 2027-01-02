using System.Numerics;
using Eevo.Core;
using NUnit.Framework;

namespace Eevo.Tests.EditMode
{
    /// <summary>
    /// Engine-free NUnit verification suite covering locked Core contracts:
    /// EnergyBank (D-35/36/54/78), ParryRule (D-60/65/70/83/87),
    /// GrappleSpring (D-96), ZeroGravityPhysics (D-76/79/92b), and ChimeSeed/RoomEnv (D-50/85/98).
    /// </summary>
    [TestFixture]
    public sealed class EevoCoreTests
    {
        [Test]
        public void EnergyBank_StationaryPercentageRegen_IsInvariantToMaxCapacity()
        {
            var small = new EnergyBank(maxNormalEnergy: 100.0f, baseRegenDuration: 5.0f);
            var large = new EnergyBank(maxNormalEnergy: 250.0f, baseRegenDuration: 5.0f);

            small.TrySpend(100.0f);
            large.TrySpend(250.0f);

            // Moving while NOT exhausted still recovers under D-78; test non-exhausted 50% fill invariance.
            small.ResetFull();
            large.ResetFull();
            small.TrySpend(50.0f);
            large.TrySpend(125.0f);

            // D-35: Non-exhausted regen must NOT start while moving.
            small.Tick(1.0f, isStationary: false, isActivelyHoldingSkill: false);
            large.Tick(1.0f, isStationary: false, isActivelyHoldingSkill: false);
            Assert.AreEqual(0.5f, small.NormalRatio, 1e-4f);
            Assert.AreEqual(0.5f, large.NormalRatio, 1e-4f);

            // D-36: Wait past delay, then both refill at the exact same percentage rate (20%/s).
            small.Tick(0.2f, isStationary: true, isActivelyHoldingSkill: false);
            large.Tick(0.2f, isStationary: true, isActivelyHoldingSkill: false);
            small.Tick(1.0f, isStationary: true, isActivelyHoldingSkill: false);
            large.Tick(1.0f, isStationary: true, isActivelyHoldingSkill: false);

            Assert.AreEqual(small.NormalRatio, large.NormalRatio, 1e-4f);
            Assert.Greater(small.NormalRatio, 0.70f);
        }

        [Test]
        public void EnergyBank_OverchargeBackupBattery_RefillsFullNormalOnZero()
        {
            var bank = new EnergyBank(maxNormalEnergy: 100.0f, overchargeMaxSlots: 2);
            bank.GrantFullAndOvercharge(1);
            Assert.AreEqual(1, bank.OverchargeSlotCount);

            // Spending down to 10 must not touch the overcharge slot (D-54).
            Assert.IsTrue(bank.TrySpend(90.0f));
            Assert.AreEqual(1, bank.OverchargeSlotCount);
            Assert.AreEqual(10.0f, bank.NormalEnergy, 1e-4f);

            // Hitting 0 consumes 1 full overcharge slot and refills normal to 100%.
            Assert.IsTrue(bank.TrySpend(15.0f));
            Assert.AreEqual(0, bank.OverchargeSlotCount);
            Assert.AreEqual(100.0f, bank.NormalEnergy, 1e-4f);
            Assert.IsFalse(bank.IsExhausted);

            // Now hitting 0 without backup triggers exhaustion.
            Assert.IsTrue(bank.TrySpend(100.0f));
            Assert.IsTrue(bank.IsExhausted);
            Assert.IsFalse(bank.CanSpend(1.0f));

            // D-78: Exhausted auto-regens even while moving!
            bank.Tick(5.2f, isStationary: false, isActivelyHoldingSkill: false);
            Assert.IsFalse(bank.IsExhausted);
            Assert.AreEqual(100.0f, bank.NormalEnergy, 1e-4f);
        }

        [Test]
        public void EnergyBank_PowerZone_PinsNormalEnergyWithoutGrantingOvercharge()
        {
            var bank = new EnergyBank(maxNormalEnergy: 100.0f, overchargeMaxSlots: 2);
            bank.SetInPowerZone(true);
            Assert.IsTrue(bank.TrySpend(500.0f));
            Assert.AreEqual(100.0f, bank.NormalEnergy, 1e-4f);
            Assert.AreEqual(0, bank.OverchargeSlotCount);
        }

        [Test]
        public void ParryRule_RespectsLightVsHeavy_SwallowAndGroundWaveBoundaries()
        {
            // D-87: Ground waves are strictly unparryable even inside active heavy window.
            var heavyInput = new ParryInput(ParryTier.Heavy, true, true, true, false);
            ParryDecision waveRes = ParryRule.EvaluateIncoming(in heavyInput, ThreatKind.BossGroundWave);
            Assert.AreEqual(ParryOutcome.HitUnparryable, waveRes.Outcome);

            // D-87: Only light LB captures swallowable projectile into D-60 time-stop.
            var lightInput = new ParryInput(ParryTier.Light, true, true, true, false);
            ParryDecision swallowRes = ParryRule.EvaluateIncoming(in lightInput, ThreatKind.SwallowableProjectile);
            Assert.AreEqual(ParryOutcome.SwallowCapture, swallowRes.Outcome);
            Assert.IsTrue(swallowRes.EntersSwallowTimeStop);

            ParryDecision heavyProjRes = ParryRule.EvaluateIncoming(in heavyInput, ThreatKind.SwallowableProjectile);
            Assert.AreEqual(ParryOutcome.HeavyDeflect, heavyProjRes.Outcome);
            Assert.IsFalse(heavyProjRes.EntersSwallowTimeStop);

            // D-83: Light LB against heavy red laser drains 40% energy and hints [B+LB]; Heavy deflects cleanly.
            ParryDecision lightVsLaser = ParryRule.EvaluateIncoming(in lightInput, ThreatKind.HeavyRedLaserAttack);
            Assert.AreEqual(ParryOutcome.GuardDrainEnergy, lightVsLaser.Outcome);
            Assert.AreEqual(EevoConfig.LightVsHeavyDrainRatio, lightVsLaser.DrainRatioOfMax, 1e-4f);
            Assert.AreEqual("[B+LB]", lightVsLaser.HintTag);

            ParryDecision heavyVsLaser = ParryRule.EvaluateIncoming(in heavyInput, ThreatKind.HeavyRedLaserAttack);
            Assert.AreEqual(ParryOutcome.HeavyDeflect, heavyVsLaser.Outcome);
            Assert.IsTrue(heavyVsLaser.GrantsFullEnergyAndOvercharge);
        }

        [Test]
        public void ParryRule_ZeroRecoveryOnSuccess_AndWhiffRecoveryOnMiss()
        {
            ParryState state = default;
            Assert.IsTrue(ParryRule.BeginLight(ref state));
            ParryRule.NotifySuccess(ref state);
            ParryRule.Tick(ref state, 0.30f);
            Assert.IsFalse(state.IsWhiffLocked);

            // Missing window enters whiff recovery (0.16s light / 0.24s heavy per D-70).
            Assert.IsTrue(ParryRule.BeginLight(ref state));
            ParryRule.Tick(ref state, EevoConfig.LightParryWindow + 0.01f);
            Assert.IsTrue(state.IsWhiffLocked);
            Assert.AreEqual(EevoConfig.LightParryWhiffRecovery, state.WhiffRecoveryTimer, 1e-3f);

            ParryRule.Tick(ref state, EevoConfig.LightParryWhiffRecovery + 0.01f);
            Assert.IsFalse(state.IsWhiffLocked);

            Assert.IsTrue(ParryRule.BeginHeavy(ref state));
            ParryRule.Tick(ref state, EevoConfig.HeavyParryWindow + 0.01f);
            Assert.IsTrue(state.IsWhiffLocked);
            Assert.AreEqual(EevoConfig.HeavyParryWhiffRecovery, state.WhiffRecoveryTimer, 1e-3f);
        }

        [Test]
        public void ParryRule_HeavyUpgradeGraceAndCap()
        {
            ParryState state = default;
            Assert.IsTrue(ParryRule.BeginLight(ref state));
            ParryRule.Tick(ref state, 0.08f);
            Assert.IsTrue(ParryRule.TryUpgradeToHeavy(ref state, canAffordHeavy: true));
            Assert.AreEqual(ParryTier.Heavy, state.ActiveTier);
            Assert.LessOrEqual(state.ElapsedInWindow + state.WindowTimer, EevoConfig.HeavyUpgradeTotalCap + 1e-4f);
        }

        [Test]
        public void GrappleSpring_PullsStraightDownFromAbove_AndSettlesWithoutPopUp()
        {
            Vector2 anchor = new Vector2(20.6f, 3.0f);
            Vector2 pos = new Vector2(20.6f, 8.6f);
            Vector2 vel = Vector2.Zero;

            // First step must accelerate strictly downward with zero upward pop-up (D-96).
            pos = GrappleSpring.Step(pos, vel, anchor, 0.02f, out vel);
            Assert.Less(vel.Y, 0.0f);
            Assert.Less(pos.Y, 8.6f);
            Assert.AreEqual(20.6f, pos.X, 1e-4f);

            // Simulate holding RT continuously: player oscillates and settles near anchor without detaching.
            bool overshotBelow = false;
            for (int i = 0; i < 400; i++)
            {
                pos = GrappleSpring.Step(pos, vel, anchor, 0.01f, out vel);
                if (pos.Y < anchor.Y - 0.1f) overshotBelow = true;
            }

            Assert.IsTrue(overshotBelow, "Under-damped spring should overshoot gently past anchor.");
            Assert.Less(Vector2.Distance(pos, anchor), 0.35f, "Held spring grapple should settle cleanly near anchor.");

            Vector2 preserved = GrappleSpring.ComputeReleaseVelocity(new Vector2(3.0f, -4.0f), jumpPressed: false);
            Assert.AreEqual(-4.0f, preserved.Y, 1e-4f);
            Vector2 jumped = GrappleSpring.ComputeReleaseVelocity(new Vector2(3.0f, -4.0f), jumpPressed: true);
            Assert.AreEqual(EevoConfig.GrappleJumpPopSpeed, jumped.Y, 1e-4f);
        }

        [Test]
        public void ZeroGravityPhysics_AimNeverAltersVelocity_AndVacuumHasZeroDrag()
        {
            Vector2 vel = new Vector2(6.0f, 2.0f);
            Vector2 aim = Vector2.UnitY;

            // D-76 / D-92b: Turning aim does not touch velocity.
            Vector2 nextAim = ZeroGravityPhysics.StepAim(aim, new Vector2(1.0f, 0.0f), 0.1f);
            Assert.Greater(nextAim.X, 0.5f);

            // D-92b: Vacuum applies strictly zero drag (pure inertia).
            Vector2 vacVel = ZeroGravityPhysics.StepVelocity(vel, Vector2.Zero, inVacuum: true, holdingUmbrellaBrake: true, dt: 1.0f);
            Assert.AreEqual(vel.X, vacVel.X, 1e-5f);
            Assert.AreEqual(vel.Y, vacVel.Y, 1e-5f);

            // D-79: Jelly propulsion fails in vacuum, succeeds along aim in air.
            Assert.IsFalse(ZeroGravityPhysics.TryJellyImpulse(Vector2.Zero, nextAim, inVacuum: true, out Vector2 failVel));
            Assert.AreEqual(Vector2.Zero, failVel);

            Assert.IsTrue(ZeroGravityPhysics.TryJellyImpulse(Vector2.Zero, new Vector2(0.0f, 1.0f), inVacuum: false, out Vector2 airVel));
            Assert.AreEqual(EevoConfig.JellyBoost, airVel.Y, 1e-4f);

            // Pressurized air brake (28.0) stops far faster than coast (2.4).
            Vector2 coast = ZeroGravityPhysics.StepVelocity(new Vector2(10.0f, 0.0f), Vector2.Zero, false, false, 0.3f);
            Vector2 brake = ZeroGravityPhysics.StepVelocity(new Vector2(10.0f, 0.0f), Vector2.Zero, false, true, 0.3f);
            Assert.Less(brake.X, coast.X);
        }

        [Test]
        public void ChimeSeedAndEnv_AreDeterministicAndEnforceWhitelistAndOwnership()
        {
            var seedA = new ChimeSeed(53);
            var seedB = new ChimeSeed(1053); // Wraps identically to Chime-053.
            Assert.AreEqual("Chime-053", seedA.ShipId);
            Assert.AreEqual(seedA.ShipId, seedB.ShipId);

            int[] whitelist = { 0, 1, 2 };
            int[] dmgA = seedA.PickDamagedCabinIndices(16, 2, whitelist);
            int[] dmgB = seedB.PickDamagedCabinIndices(16, 2, whitelist);
            Assert.AreEqual(dmgA.Length, 2);
            CollectionAssert.AreEqual(dmgA, dmgB);
            foreach (int idx in dmgA)
            {
                Assert.GreaterOrEqual(idx, 3, "Protected whitelist cabins must never be picked.");
            }

            // D-85: Outage rooms keep >= 25% brightness.
            RoomEnv outage = RoomEnv.StandardGravity(1.0f, powered: false);
            Assert.AreEqual(0.25f, outage.AmbientBrightnessFactor, 1e-4f);

            // D-85: last_touched_by_player prevents passive wind cheese damage.
            var ownership = new PlayerTouchOwnership();
            Assert.IsFalse(ownership.CanCreditBossDamage(targetVulnerable: true));
            ownership.MarkPlayerTouch(12.5);
            Assert.IsTrue(ownership.CanCreditBossDamage(targetVulnerable: true));
            ownership.ClearOwnership();
            Assert.IsFalse(ownership.CanCreditBossDamage(targetVulnerable: true));
        }
    }
}
