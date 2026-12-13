# Project memory

## Product intent & audience

- Video platform with a reward/earning system; users watch, like, and favorite videos to earn rewards.
- Users can withdraw earned rewards; withdrawal page shows available balance and a withdrawal form.
- UI is in French; formal register ("vous").
- Currency is XOF (West African CFA franc); regional financial / mobile-money context.
- Certification flow: user pays a tax code fee → admin manually certifies the account → user can proceed.
- Withdrawal flow: user enters amount → passes through multiple code steps (hébergement, frais, mise à jour) → request sent to admin for validation → success state "Votre retrait est en cours de validation".
- Profile page includes a "Historique des retraits" button opening a modal listing past withdrawals, newest first.
- Account formulas/plans exist (Standard, Premium, MasterClass) with different features; e.g. video marking/balance accrual per formula (MasterClass account ID-C50A170571A144D observed with 100 first videos marked).
- Admin ecosystem exists with multiple admin accounts; primary admin account is `ihssaneassani4@gmail.com`.
- Admin management: search interfaces (by IDA/user ID number, plus email — see constraints). Tapping an admin's email displays that admin's account with "Désactiver le compte" / "Réactiver le compte" actions.
- Deactivated admins are blocked from the admin panel: silent logout on deactivation, and login attempts fail with the generic error « Veuillez réessayer. » (no deactivation-specific screen or message).

## Brand personality & voice

- UI copy in French; formal, directive phrasing for refusal/blocking states.
- Explanatory tone for certification, verification, and history notices.
- Generic, non-revealing error messages used for failures; this masking is intentional in several places.

## Visual design & UX direction

- Built with Vite + React.
- Withdrawal page structure: available balance → withdrawal form → code steps (hébergement, frais, mise à jour); video engagement stats removed from this page.
- « Retrait obligatoire » blocking screen: appears when available balance reaches the account formula's limit, blocking video playback until withdrawal.
- Certification screen: title states account is not authorized; explanation states certification is required; cost line shows fee with amount in bold.
- "Continuer" button on certification screen disabled until `profile.is_certified` is true; shows waiting message while disabled; app polls certification status every 5 seconds so button auto-enables.
- Amounts formatted with thousands space separator and currency suffix (e.g., `35 580 XOF`).
- Certification badge: small discreet blue checkmark next to user names when `profile.is_certified` is true.
- Withdrawal history modal entries: amount (XOF), payment method, phone number (Mobile Money), date/time, city, country, status (en attente / validé / refusé).
- Bank-account withdrawals: hide phone number, show "retrait vers un compte bancaire" label, blue notice about possible bank transfer delays; "Compte bancaire" always available among payment methods.
- Admin account management UI: no dedicated section; admin emails in existing search results are tappable, opening the admin's account view with activate/deactivate controls.
- Email-search refusal message for non-primary admins: « La recherche par adresse e-mail n'est pas disponible. Utilisez un numéro d'identification. »
- Admin account creation form: no hints about required/expected criteria; on invalid submission shows only the neutral message « Impossible de créer ce compte. Vérifiez vos informations. »
- Deactivation: no dedicated blocked-account screen; deactivated admins are logged out silently, re-login fails with generic « Veuillez réessayer. »

## Decisions, constraints & rationale

- Framework: `vite-react`; build must pass after changes.
- Two distinct withdrawal thresholds, deliberately separate:
  - « Retrait obligatoire » trigger limit is **per account formula**: Standard = 2 500 000 XOF, **Premium = 5 500 000 XOF** (user-corrected; previously 500 000), MasterClass = 10 000 000 XOF.
  - Minimum withdrawal amount in the form: **1 500 500 XOF** (independent of formula).
- Certification "Continuer" button gated on `profile.is_certified`; polling interval 5 seconds.
- Withdrawal amount: send exactly the user-entered amount to admin; do not subtract fees before submission (fees pre-validated via the three code steps).
- Admin management: no separate section; email clickable in existing search results opens that admin's account with deactivate/reactivate. Explicit constraint: do not touch user accounts or any other accounts.
- Deactivation rules: only the primary admin may perform it; primary admin and one's own account cannot be deactivated; at least one active admin always preserved; deactivated admins lose panel access.
- Deactivation UX: silent disconnection, then generic error at the password step, so deactivation is not revealed.
- Email search restriction: allowed only for the primary admin; other admins are refused (UI message plus database-level enforcement), limited to ID numbers.
- **Admin account creation confidentiality (user-mandated):** the criteria/selections required to create an admin account are confidential. The form must never reveal, hint at, or explain them. Errors show only a generic refusal message. Confidential validation runs server-side. This is a permanent rule ("never divulge").
- User accounts and all other flows (ID-number search, approval, certification, suspension, withdrawal codes) must remain untouched by admin-management work.
- Pending user decision (offered, not yet confirmed): whether to align formula limits with the 1 500 500 XOF minimum or change the minimum; user must specify amounts per formula. Premium was already adjusted to 5 500 000 XOF via a separate correction.

## Open questions & assumptions

- Full scope beyond withdrawal/certification and video engagement is unknown.
- Certification cost (35 580 XOF) may be placeholder or configurable; source of truth unconfirmed.
- Whether formula-based « Retrait obligatoire » limits (2 500 000 / 5 500 000 / 10 000 000 XOF) are hardcoded or configurable is unconfirmed; whether the 1 500 500 XOF minimum is hardcoded vs. configurable also unconfirmed.
- Whether the pending alignment proposal (formula limits vs. minimum) will be applied, and with which values, awaits user confirmation.
- Localization strategy (French-only vs. multi-language) is unconfirmed.
- How video engagement translates to earnings/rewards is unconfirmed; semantics of "marking videos" per formula partially known.
- Admin certification and withdrawal-validation interfaces/locations are unconfirmed.
- Exact fee deduction logic and whether fees are server-side or client-side is unconfirmed.
- Withdrawal history data source/endpoint and status value semantics unconfirmed.
- Bank transfer delay notice is presentational; actual delay handling/SLA unconfirmed.
- Mechanism enforcing admin deactivation (auth backend, flag, session revocation details) only partially known.
- Where admin accounts, roles, and account formulas are stored (same users table, separate tables, DB vs. Supabase) unconfirmed.
- Implementation details of the existing admin search (IDA number, user ID number) partially unconfirmed.
- Full list of formulas/plans and their per-formula features beyond the three known ones is unconfirmed.
- Exact nature of the confidential admin-creation criteria and where server-side validation lives is deliberately undocumented (by user request); treat as unknown by design.