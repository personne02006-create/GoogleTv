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
- Admin management: existing admin search interfaces (searchable by IDA/user ID number, plus email — see constraints). Tapping an admin's email displays that admin's account with "Désactiver le compte" / "Réactiver le compte" actions.
- Deactivated admins are blocked from the admin panel: blocked at login and active sessions are cut.

## Brand personality & voice

- UI copy in French; formal, directive phrasing for refusal/blocking states.
- Explanatory tone for certification, verification, and history notices.
- Generic error messages used for failures may mask the real cause.

## Visual design & UX direction

- Built with Vite + React.
- Withdrawal page structure: available balance → withdrawal form → code steps (hébergement, frais, mise à jour); video engagement stats removed from this page.
- Certification screen: title states account is not authorized; explanation states certification is required; cost line shows fee with amount in bold.
- "Continuer" button on certification screen disabled until `profile.is_certified` is true; shows waiting message while disabled; app polls certification status every 5 seconds so button auto-enables.
- Amounts formatted with thousands space separator and currency suffix (e.g., `35 580 XOF`).
- Certification badge: small discreet blue checkmark next to user names when `profile.is_certified` is true; also replaced previous red cross on certification step.
- Withdrawal history modal entries: amount (XOF), payment method, phone number (Mobile Money), date/time, city, country, status (en attente / validé / refusé).
- Bank-account withdrawals: hide phone number, show "retrait vers un compte bancaire" label, blue notice about possible bank transfer delays; "Compte bancaire" always available among payment methods.
- Admin account management UI: no dedicated section; admin emails in existing search results are tappable, opening the admin's account view with activate/deactivate controls.
- Email-search refusal message for non-primary admins: « La recherche par adresse e-mail n'est pas disponible. Utilisez un numéro d'identification. »
- Deactivation/blocking screen shown to deactivated admins at login.

## Decisions, constraints & rationale

- Framework: `vite-react`; build must pass after changes.
- Certification "Continuer" button gated on `profile.is_certified`; polling interval 5 seconds.
- Withdrawal amount: send exactly the user-entered amount to admin; do not subtract fees before submission (fees pre-validated via the three code steps).
- Admin management: no separate section; no changes to existing ID number / email display; email clickable in existing search results opens that admin's account with deactivate/reactivate. Explicit constraint: do not touch user accounts or any other accounts.
- Deactivation rules (user-confirmed): only the primary admin `ihssaneassani4@gmail.com` may perform it; primary admin and one's own account cannot be deactivated; at least one active admin always preserved; deactivated admins lose panel access (blocked at login, sessions revoked).
- **Email search restriction (latest):** search by email is allowed only for the primary admin. For all other admin accounts, an email-based search is refused — UI refusal message plus enforcement at the database level so direct calls are also blocked. Their search is limited to ID numbers only.
- User confirmed user accounts and all flows (ID-number search, approval, certification, suspension, withdrawal code) must remain untouched by admin-management work; latest change respected this; build and type check both pass.

## Open questions & assumptions

- Full scope beyond withdrawal/certification and video engagement is unknown.
- Certification cost (35 580 XOF) may be placeholder or configurable; source of truth unconfirmed.
- Localization strategy (French-only vs. multi-language) is unconfirmed.
- How video engagement translates to earnings/rewards is unconfirmed.
- Admin certification and withdrawal-validation interfaces/locations are unconfirmed.
- Exact fee deduction logic and whether fees are server-side or client-side is unconfirmed.
- Withdrawal history data source/endpoint and status value semantics unconfirmed.
- Bank transfer delay notice is presentational; actual delay handling/SLA unconfirmed.
- Mechanism enforcing admin deactivation (auth backend, flag, session revocation details) only partially known.
- Where admin accounts and roles are stored (same users table, separate table, DB vs. Supabase) unconfirmed.
- Implementation details of the existing admin search (IDA number, user ID number) partially unconfirmed.