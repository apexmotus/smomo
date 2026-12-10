import localFont from 'next/font/local';

/**
 * Display face for the SMOMO 2.0 landing page. Loaded here (not in the root layout)
 * so the other pages don't pay for a font they don't use. DM Sans (UI/body) is already
 * provided by the root layout as --font-dmsans.
 */
// Self-hosted, like DM Sans in the root layout: no download from Google at build time.
export const grotesk = localFont({
  src: '../../../../packages/ui-tokens/fonts/space-grotesk-latin-wght.woff2',
  weight: '300 700',
  variable: '--font-grotesk',
  display: 'swap',
});
