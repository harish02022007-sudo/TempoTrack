import React, { useEffect, useState } from 'react';
import { Truck } from 'lucide-react';

interface SplashOverlayProps {
  durationMs?: number;
}

/**
 * Smooth animated launch splash screen matching the Flutter mobile app's
 * TempoTrack logo animation (~2.0s total with graceful fade-out).
 */
export const SplashOverlay: React.FC<SplashOverlayProps> = ({ durationMs = 2000 }) => {
  const [phase, setPhase] = useState<'visible' | 'fading' | 'done'>('visible');

  useEffect(() => {
    const fadeTimer = window.setTimeout(() => setPhase('fading'), durationMs);
    const doneTimer = window.setTimeout(() => setPhase('done'), durationMs + 480);
    return () => {
      window.clearTimeout(fadeTimer);
      window.clearTimeout(doneTimer);
    };
  }, [durationMs]);

  if (phase === 'done') return null;

  return (
    <div
      aria-label="Loading TempoTrack"
      className={`fixed inset-0 z-[100] flex flex-col items-center justify-center overflow-hidden bg-gradient-to-br from-[#071327] via-[#0e2a5c] to-[#1d4ed8] transition-opacity duration-500 ${
        phase === 'fading' ? 'pointer-events-none opacity-0' : 'opacity-100'
      }`}
    >
      {/* Decorative floating geometric shapes */}
      <div className="tt-float pointer-events-none absolute -left-16 top-16 h-64 w-64 rounded-full bg-cyan-400/15 blur-2xl" />
      <div className="tt-float-delayed pointer-events-none absolute -right-20 bottom-20 h-72 w-72 rounded-full bg-emerald-400/15 blur-2xl" />
      <div className="tt-float pointer-events-none absolute right-24 top-24 h-16 w-16 rotate-45 rounded-2xl border border-white/15 bg-white/5" />
      <div className="tt-float-delayed pointer-events-none absolute bottom-28 left-24 h-12 w-12 rounded-full border border-cyan-300/25 bg-cyan-300/10" />

      {/* Pulsing halo + logo badge */}
      <div className="relative flex items-center justify-center">
        <span className="tt-pulse-halo absolute h-36 w-36 rounded-full bg-cyan-400/30" />
        <div className="tt-pop-in relative flex h-28 w-28 items-center justify-center rounded-3xl bg-gradient-to-br from-blue-600 via-blue-500 to-cyan-400 shadow-[0_18px_50px_rgba(34,211,238,0.45)] ring-1 ring-white/25">
          <Truck className="h-14 w-14 text-white drop-shadow" />
        </div>
      </div>

      {/* Staggered title & tagline */}
      <div className="tt-fade-up mt-8 text-center" style={{ animationDelay: '0.28s' }}>
        <h1 className="tt-shimmer-text text-4xl font-black tracking-wide sm:text-5xl">
          TempoTrack
        </h1>
        <p className="mt-2 text-sm font-medium tracking-wide text-cyan-100/80">
          Smart Transportation • Admin Command Center
        </p>
      </div>

      {/* Progress bar */}
      <div
        className="tt-fade-up mt-12 h-1.5 w-48 overflow-hidden rounded-full bg-white/15"
        style={{ animationDelay: '0.35s' }}
      >
        <div className="tt-progress-bar h-full rounded-full bg-gradient-to-r from-cyan-300 via-blue-300 to-emerald-300" />
      </div>
    </div>
  );
};
