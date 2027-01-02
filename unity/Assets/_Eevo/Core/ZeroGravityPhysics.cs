using System;
using System.Numerics;

namespace Eevo.Core
{
    /// <summary>
    /// Pure 0.0g flight physics enforcing D-76, D-79, and D-92b:
    /// - Directional input ONLY rotates aim orientation; it never pushes velocity directly.
    /// - Pressurized air applies low coast drag (2.4) or strong umbrella brake drag (28.0).
    /// - Vacuum applies zero aerodynamic drag (0.0 pure inertia) and disables jellyfish propulsion.
    /// </summary>
    public static class ZeroGravityPhysics
    {
        /// <summary>
        /// Smoothly turns <paramref name="currentAim"/> toward <paramref name="inputDir"/> without altering velocity.
        /// </summary>
        public static Vector2 StepAim(
            Vector2 currentAim,
            Vector2 inputDir,
            float dt,
            float turnSpeed = EevoConfig.ZeroGAimTurnSpeed)
        {
            Vector2 safeAim = EevoCoreMath.SafeNormalize(currentAim, Vector2.UnitY);
            if (dt <= 0.0f || inputDir.LengthSquared() <= 0.04f)
            {
                return safeAim;
            }

            Vector2 targetDir = EevoCoreMath.SafeNormalize(inputDir, safeAim);
            float currentAngle = MathF.Atan2(safeAim.Y, safeAim.X);
            float targetAngle = MathF.Atan2(targetDir.Y, targetDir.X);
            float delta = EevoCoreMath.WrapAngleRad(targetAngle - currentAngle);
            float maxStep = MathF.Max(0.0f, turnSpeed) * dt;
            float nextAngle = MathF.Abs(delta) <= maxStep
                ? targetAngle
                : currentAngle + MathF.Sign(delta) * maxStep;

            return new Vector2(MathF.Cos(nextAngle), MathF.Sin(nextAngle));
        }

        /// <summary>
        /// Integrates external wind acceleration and atmospheric drag (zero drag in vacuum).
        /// </summary>
        public static Vector2 StepVelocity(
            Vector2 currentVel,
            Vector2 windAccel,
            bool inVacuum,
            bool holdingUmbrellaBrake,
            float dt)
        {
            if (dt <= 0.0f) return currentVel;

            Vector2 vel = currentVel + windAccel * dt;
            if (inVacuum)
            {
                // D-92b: Vacuum applies strictly zero drag (pure Newtonian drift).
                float vacDecel = EevoConfig.ZeroGVacuumDrag * dt;
                return vacDecel <= 0.0f ? vel : ApplyLinearDrag(vel, vacDecel);
            }

            float decelRate = holdingUmbrellaBrake
                ? EevoConfig.ZeroGAirBrakeDecel
                : EevoConfig.ZeroGAirCoastDecel;

            return ApplyLinearDrag(vel, decelRate * dt);
        }

        /// <summary>
        /// Attempts a jellyfish impulse strictly along <paramref name="aimDir"/>.
        /// Fails in vacuum where no air exists to push against (D-79).
        /// </summary>
        public static bool TryJellyImpulse(
            Vector2 currentVel,
            Vector2 aimDir,
            bool inVacuum,
            out Vector2 nextVel,
            float boost = EevoConfig.JellyBoost)
        {
            if (inVacuum)
            {
                nextVel = currentVel;
                return false;
            }

            Vector2 dir = EevoCoreMath.SafeNormalize(aimDir, Vector2.UnitY);
            float maxResultSpeed = MathF.Max(currentVel.Length(), boost * 1.45f);
            nextVel = EevoCoreMath.ClampLength(currentVel + dir * boost, maxResultSpeed);
            return true;
        }

        private static Vector2 ApplyLinearDrag(Vector2 vel, float maxDelta)
        {
            float speed = vel.Length();
            if (speed <= 1e-6f || maxDelta <= 0.0f) return vel;
            if (speed <= maxDelta) return Vector2.Zero;
            return vel * ((speed - maxDelta) / speed);
        }
    }
}
