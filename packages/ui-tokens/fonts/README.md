# Fonts

The SMOMO typefaces, self-hosted so that building the web app and the Console never depends on
downloading fonts from Google. `next/font/local` in each app loads these files.

| File | Typeface | Weights | Used for |
|---|---|---|---|
| `dm-sans-latin-wght.woff2` | DM Sans (variable) | 400–700 | UI and body text (`--font-dmsans`) |
| `space-grotesk-latin-wght.woff2` | Space Grotesk (variable) | 300–700 | Display headings (`--font-grotesk`) |

Both are the Latin subset that Google Fonts served on 10 December 2026 (`fonts.gstatic.com`,
DM Sans v17, Space Grotesk v22). Both are licensed under the SIL Open Font License 1.1; the
licences are in `OFL-DMSans.txt` and `OFL-SpaceGrotesk.txt` and must stay with the files.
