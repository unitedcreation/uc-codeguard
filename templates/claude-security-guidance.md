# UC-Sicherheits-Guidance (uc-codeguard)

Zusätzlicher Kontext für die KI-Reviews des offiziellen security-guidance-Plugins.
Liegt nach /uc-secure-init unter `.claude/claude-security-guidance.md`.

## Allgemein
- Secrets ausschließlich aus Umgebungsvariablen laden (Vercel/Supabase/`.env`), nie inline.
- `NEXT_PUBLIC_*` / `PUBLIC_*` sind clientseitig sichtbar — niemals Secrets so präfixen.

## Next.js (App Router)
- Server Actions und Route Handler: Eingaben validieren, Auth vor jedem DB-Zugriff prüfen.
- Keine Service-Keys in Client Components oder `use client`-Dateien.

## Astro
- `.astro`-Endpoints (`/pages/api`): Methoden whitelisten, Eingaben validieren.
- Server-only Secrets nicht über `import.meta.env.PUBLIC_*` ausgeben.

## WordPress / PHP
- Nonces (`wp_verify_nonce`) und Capability-Checks (`current_user_can`) vor Schreib-Aktionen.
- `$wpdb`-Queries immer mit `$wpdb->prepare()`; Ausgaben mit `esc_html`/`esc_attr` escapen.
