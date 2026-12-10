# Project memory

## Product intent & audience

- Video platform with a reward/earning system; users watch, like, and favorite videos to earn rewards.
- Users can withdraw earned rewards; withdrawal page shows available balance and a withdrawal form.
- UI is in French; formal register ("vous").
- Currency is XOF (West African CFA franc); regional financial / mobile-money context.
- Certification flow: user pays a tax code fee → admin manually certifies the account → user can proceed.
- Withdrawal flow: user enters amount → passes through multiple code steps (hébergement, frais, mise à jour) → request sent to admin for validation → success state "Votre retrait est en cours de validation".
- Profile page includes a "Historique des retraits" button opening a modal listing past withdrawals, newest first.
- Admin ecosystem exists with multiple admin accounts; primary admin account is `ihssaneassani4@gmail.com`.
- Admin management: in existing admin search interfaces (searchable by IDA number, user ID number, and now also email address), tapping an admin's email displays that admin's account with "Désactiver le compte" / "Réactiver le compte" actions. User accounts and all other accounts remain untouched.
- Deactivated admins are blocked from the admin panel: blocked at login and active sessions are cut.

## Brand personality & voice

- UI copy in French; formal, directive phrasing for refusal/blocking states.
- Explanatory tone for certification, verification, and history notices.
- Generic error messages used for failures (e.g., "Votre demande n'a pas pu être envoyée…"); may mask the real cause.

## Visual design & UX direction

- Built with Vite + React.
- Withdrawal page structure: available balance → withdrawal form → code steps (hébergement, frais, mise à jour).
- Video engagement statistics removed from withdrawal page; only balance and code level remain.
- Certification screen: title states account is not authorized; explanation states certification is required; cost line shows fee with amount in bold.
- "Continuer" button on certification screen disabled until `profile.is_certified` is true; shows waiting message while disabled.
- App polls certification status every 5 seconds so button auto-enables once admin certifies.
- Amounts formatted with thousands space separator and currency suffix (e.g., `35 580 XOF`).
- Certification badge: blue checkmark icon; shown next to user names only when `profile.is_certified` is true; small/discreet; also replaces previous red cross on certification step.
- Withdrawal history modal entries show: amount (XOF), payment method, phone number (Mobile Money), date and time, city, country, status (en attente / validé / refusé).
- Bank-account withdrawals: hide phone number, show "retrait vers un compte bancaire" label, add blue notice about possible bank transfer delays.
- "Compte bancaire" always available among payment methods.
- Admin account management UI: no dedicated section; admin emails in existing search results are tappable (search also accepts an email in place of the ID number), opening the admin's account view with activate/deactivate controls.
- Deactivation/blocking screen shown to deactivated admins at login.

## Decisions, constraints & rationale

- Framework: `vite-react`.
- Build must pass after changes.
- Removed video statistics from withdrawal page per user request.
- Certification "Continuer" button gated on `profile.is_certified`; admin must certify before user proceeds.
- Polling interval for certification status: 5 seconds.
- Blue checkmark badge replaced red cross on certification step per user request; reused next to certified user names and in profile.
- Withdrawal amount fix: send exactly the user-entered amount to admin; do not subtract fees before submission. Fees considered already validated after the three code steps (hébergement, frais, mise à jour).
- "Historique des retraits" modal in profile surfaces per-withdrawal details and explicit bank-account handling.
- Admin management (user-confirmed direction): no separate "Recherche des administrateurs" section; no changes to existing ID number / email display. Each admin's email is clickable in existing search results; clicking opens that admin's account with deactivate/reactivate. Explicit constraint: do not touch user accounts or any other accounts — only this admin-email interaction.
- Email search + deactivation implemented (user-confirmed): deactivated admins lose panel access (blocked at login, sessions revoked); only the primary admin `ihssaneassani4@gmail.com` may perform this action; the primary admin and one's own account cannot be deactivated; at least one active admin is always preserved.
- Withdrawal flow and user accounts are intentionally unchanged by admin-management work.

## Open questions & assumptions

- Full scope beyond withdrawal/certification and video engagement is unknown.
- Certification cost (35 580 XOF) may be placeholder or configurable; source of truth unconfirmed.
- Localization strategy (French-only vs. multi-language) is unconfirmed.
- How video engagement translates to earnings/rewards is unconfirmed.
- Admin certification and withdrawal-validation interfaces/locations are unconfirmed.
- Exact fee deduction logic and whether fees are server-side or client-side is unconfirmed; current fix assumes fees are pre-validated via codes.
- Withdrawal history data source/endpoint and status value semantics unconfirmed.
- Bank transfer delay notice is presentational; actual delay handling/SLA unconfirmed.
- Mechanism enforcing admin deactivation (auth backend, flag, session revocation details) only partially known; blocking screen and session cut implemented but underlying storage unconfirmed.
- Where admin accounts and roles are stored (same users table, separate table, DB vs. Supabase) unconfirmed.
- Implementation details of the existing admin search (IDA number, user ID number) and how admin accounts appear in results are partially unconfirmed.