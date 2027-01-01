import { useEffect, useState } from 'react';
import { Banknote, Check, Clock3, Copy, Eye, KeyRound, Link2, Loader2, LogOut, Search, ShieldCheck, Tags, ThumbsUp, Trash2, X } from 'lucide-react';
import { supabase } from '@/lib/supabase';

interface PendingProfile {
  id: string;
  first_name: string;
  last_name: string;
  email: string | null;
  phone: string | null;
  country: string | null;
  city: string | null;
  account_type: string | null;
  approval_status: 'pending' | 'approved' | 'rejected';
  is_certified: boolean;
  suspended_at: string | null;
  role?: string | null;
  admin_disabled_at?: string | null;
  created_at: string;
}

interface AdminPanelProps {
  email: string;
  adminUserId: string | null;
  onSignOut: () => void;
}

function identifierFor(id: string) {
  return `ID-${id.split('-').join('').slice(0, 15).toUpperCase()}`;
}

export default function AdminPanel({ email, onSignOut, adminUserId }: AdminPanelProps) {
  const isWithdrawalManager = email.trim().toLowerCase() === 'ihssaneassani4@gmail.com';
  const [found, setFound] = useState<PendingProfile | null>(null);
  const [identifier, setIdentifier] = useState('');
  const [searching, setSearching] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [message, setMessage] = useState<string | null>(null);
  const [workingId, setWorkingId] = useState<string | null>(null);

  const searchRequest = async () => {
    if (!identifier.trim()) {
      setError('Saisissez un numéro d’identification.');
      setFound(null);
      setMessage(null);
      return;
    }
    const searchValue = identifier.trim();
    if (searchValue.includes('@') && !isWithdrawalManager) {
      setError('La recherche par adresse e-mail n’est pas disponible. Utilisez un numéro d’identification.');
      setFound(null);
      setMessage(null);
      return;
    }
    setSearching(true);
    setError(null);
    setMessage(null);
    const { data, error: searchError } = searchValue.includes('@')
      ? await supabase.rpc('find_profile_by_identifier_for_admin', { p_identifier: searchValue })
      : await supabase.rpc('find_pending_profile_by_identifier', { p_identifier: searchValue });
    setSearching(false);
    if (searchError) {
      setError('La recherche n’a pas pu être effectuée.');
      setFound(null);
      return;
    }
    const result = (data?.[0] ?? null) as PendingProfile | null;
    setFound(result);
    if (!result) setError('Aucun compte ne correspond à cet identifiant.');
  };

  const updateStatus = async (id: string, status: 'approved' | 'rejected') => {
    setWorkingId(id);
    const { error: approvalError } = await supabase.rpc('approve_profile', { p_user_id: id, p_status: status });
    setWorkingId(null);
    if (approvalError) {
      setError('Le statut du compte n’a pas pu être mis à jour.');
      return;
    }
    setFound((current) => current ? { ...current, approval_status: status } : current);
    setMessage(status === 'approved' ? 'Le compte est maintenant approuvé.' : 'Le compte a été refusé.');
  };

  const updateCertification = async (id: string, certified: boolean) => {
    setWorkingId(id);
    const { error: certificationError } = await supabase.rpc('set_profile_certification', { p_user_id: id, p_certified: certified });
    setWorkingId(null);
    if (certificationError) {
      setError('La certification n’a pas pu être mise à jour.');
      return;
    }
    setFound((current) => current ? { ...current, is_certified: certified } : current);
    setMessage(certified ? 'Le compte est certifié.' : 'La certification a été retirée.');
  };

  const updateSuspension = async (id: string, suspended: boolean) => {
    setWorkingId(id);
    const { error: suspensionError } = await supabase.rpc('set_profile_suspension', { p_user_id: id, p_suspended: suspended });
    setWorkingId(null);
    if (suspensionError) {
      setError('Le statut de suspension n’a pas pu être mis à jour.');
      return;
    }
    setFound((current) => current ? { ...current, suspended_at: suspended ? new Date().toISOString() : null } : current);
    setMessage(suspended ? 'Le compte a été suspendu.' : 'Le compte a été réactivé.');
  };

  const updateAdminAccess = async (id: string, disabled: boolean) => {
    setWorkingId(id);
    const { error: accessError } = await supabase.rpc('set_admin_access', { p_admin_id: id, p_disabled: disabled });
    setWorkingId(null);
    if (accessError) {
      setError('L’accès de ce compte n’a pas pu être modifié.');
      return;
    }
    setFound((current) => current ? { ...current, admin_disabled_at: disabled ? new Date().toISOString() : null } : current);
    setMessage(disabled ? 'Le compte administrateur a été désactivé.' : 'Le compte administrateur a été réactivé.');
  };

  const updatePaymentCode = async (id: string, code: string) => {
    if (!code.trim()) {
      setError('Saisissez un code de retrait.');
      return;
    }
    setWorkingId(id);
    const { error: codeError } = await supabase.rpc('set_profile_payment_code', { p_user_id: id, p_code: code.trim() });
    setWorkingId(null);
    if (codeError) {
      setError('Le code de retrait n’a pas pu être enregistré.');
      return;
    }
    setMessage('Le code de retrait a été enregistré.');
  };

  return <div className="min-h-screen bg-[#07101c] text-slate-100">
    <header className="border-b border-white/10 bg-[#0b1524]"><div className="mx-auto flex max-w-6xl items-center justify-between px-5 py-5 sm:px-10"><div className="flex items-center gap-3"><span className="google-mark small">G</span><div><p className="text-xs font-bold uppercase tracking-[.18em] text-blue-300">Google TV</p><h1 className="text-xl font-bold text-white">Compte administratif</h1></div></div><button onClick={onSignOut} className="inline-flex items-center gap-2 rounded-xl border border-white/10 px-3 py-2 text-sm font-semibold text-slate-300 hover:bg-white/10"><LogOut className="h-4 w-4" /> Quitter</button></div></header>
    <main className="mx-auto max-w-4xl px-5 py-10 sm:px-10">
      <div className="mb-8"><h2 className="text-3xl font-black text-white">Rechercher une demande</h2><p className="mt-2 text-slate-400">Saisissez l’identifiant de l’utilisateur pour afficher sa demande.</p></div>
      <section className="rounded-3xl border border-blue-400/25 bg-[#172236] p-5 sm:p-7"><label className="mb-3 block text-sm font-bold uppercase tracking-[.12em] text-slate-300">Numéro d’identification</label><div className="flex flex-col gap-3 sm:flex-row"><input value={identifier} onChange={(event) => setIdentifier(event.target.value)} onKeyDown={(event) => { if (event.key === 'Enter') void searchRequest(); }} placeholder="ID-22984756320187" className="form-input" /><button onClick={() => void searchRequest()} disabled={searching} className="primary-button inline-flex items-center justify-center gap-2 rounded-xl px-6 py-3 font-bold disabled:opacity-60"><Search className="h-4 w-4" /> {searching ? 'Recherche…' : 'Rechercher'}</button></div></section>
      {error && <p className="mt-5 rounded-xl border border-red-400/30 bg-red-500/10 px-4 py-3 text-sm text-red-200">{error}</p>}
      {message && <p className="mt-5 rounded-xl border border-green-400/30 bg-green-500/10 px-4 py-3 text-sm text-green-200">{message}</p>}
      {found ? <ProfileResult profile={found} working={workingId === found.id} showWithdrawalActions={isWithdrawalManager} canManageAdmin={isWithdrawalManager} onAdminAccessChange={(disabled) => void updateAdminAccess(found.id, disabled)} onApprove={() => void updateStatus(found.id, 'approved')} onReject={() => void updateStatus(found.id, 'rejected')} onCertificationChange={(certified) => void updateCertification(found.id, certified)} onSuspensionChange={(suspended) => void updateSuspension(found.id, suspended)} onPaymentCodeSave={(code) => void updatePaymentCode(found.id, code)} /> : <div className="mt-10 rounded-2xl border border-white/10 bg-[#172236] p-10 text-center"><ShieldCheck className="mx-auto h-10 w-10 text-blue-300" /><p className="mt-4 text-lg font-semibold text-white">Aucun compte affiché</p><p className="mt-2 text-sm text-slate-400">Utilisez la recherche ci-dessus pour consulter un compte précis.</p></div>}
      {!isWithdrawalManager && <WithdrawalReviewSection />}
      {isWithdrawalManager && <SignupLinkGenerator adminUserId={adminUserId} />}
    </main>
  </div>;
}

interface PendingWithdrawal {
  request_id: string;
  user_id: string;
  first_name: string;
  last_name: string;
  identifier: string;
  amount: number;
  payment_method: string;
  phone: string;
  country: string;
  city: string;
  status: string;
  created_at: string;
}

function WithdrawalReviewSection() {
  const [identifier, setIdentifier] = useState('');
  const [request, setRequest] = useState<PendingWithdrawal | null>(null);
  const [searching, setSearching] = useState(false);
  const [workingId, setWorkingId] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [message, setMessage] = useState<string | null>(null);

  const searchRequest = async (): Promise<void> => {
    if (!identifier.trim()) {
      setError('Saisissez le numéro d’identification de la demande.');
      setRequest(null);
      return;
    }
    setSearching(true);
    setError(null);
    setMessage(null);
    const { data, error: searchError } = await supabase.rpc('find_pending_withdrawal_by_identifier', { p_identifier: identifier.trim() });
    setSearching(false);
    if (searchError) {
      setError('La recherche de la demande n’a pas pu être effectuée.');
      setRequest(null);
      return;
    }
    const result = (data?.[0] ?? null) as PendingWithdrawal | null;
    setRequest(result);
    if (!result) setError('Aucune demande de retrait en attente pour cet identifiant.');
  };

  const review = async (requestId: string, status: 'approved' | 'rejected'): Promise<void> => {
    setWorkingId(requestId);
    setError(null);
    setMessage(null);
    const { error: reviewError } = await supabase.rpc('review_withdrawal_request', { p_request_id: requestId, p_status: status });
    setWorkingId(null);
    if (reviewError) { setError('La demande n’a pas pu être traitée.'); return; }
    setRequest(null);
    setMessage(status === 'approved' ? 'Le retrait a été accepté.' : 'Le retrait a été refusé.');
  };

  return <section className="mt-12 rounded-2xl border border-white/10 bg-[#172236] p-5 sm:p-7">
    <div className="flex items-center gap-3"><Banknote className="h-6 w-6 text-blue-300" /><h2 className="text-2xl font-black text-white">Confirmer un retrait</h2></div>
    <p className="mt-2 text-sm text-slate-400">Recherchez l’identifiant avant d’afficher et de confirmer une demande.</p>
    <div className="mt-6 flex flex-col gap-3 sm:flex-row"><input value={identifier} onChange={(event) => setIdentifier(event.target.value)} onKeyDown={(event) => { if (event.key === 'Enter') void searchRequest(); }} placeholder="ID-22984756320187" className="form-input" /><button onClick={() => void searchRequest()} disabled={searching} className="primary-button inline-flex items-center justify-center gap-2 rounded-xl px-6 py-3 font-bold disabled:opacity-60"><Search className="h-4 w-4" /> {searching ? 'Recherche…' : 'Rechercher la demande'}</button></div>
    {request && <article className="mt-6 rounded-2xl border border-blue-400/20 bg-[#0b1524] p-5"><div className="grid gap-4 sm:grid-cols-2">
      <div><p className="text-xs uppercase tracking-wider text-slate-500">Bénéficiaire</p><p className="mt-1 font-bold text-white">{request.first_name} {request.last_name}</p><p className="mt-1 text-sm font-semibold text-blue-300">{request.identifier}</p></div>
      <div><p className="text-xs uppercase tracking-wider text-slate-500">Montant</p><p className="mt-1 text-xl font-black text-green-300">{Number(request.amount).toLocaleString('fr-FR')} XOF</p></div>
      <div><p className="text-xs uppercase tracking-wider text-slate-500">Moyen de paiement</p><p className="mt-1 text-slate-200">{request.payment_method}</p></div>
      <div><p className="text-xs uppercase tracking-wider text-slate-500">Téléphone</p><p className="mt-1 text-slate-200">{request.phone}</p></div>
      <div><p className="text-xs uppercase tracking-wider text-slate-500">Pays et ville</p><p className="mt-1 text-slate-200">{request.country} · {request.city}</p></div>
      <div><p className="text-xs uppercase tracking-wider text-slate-500">Demande reçue le</p><p className="mt-1 text-slate-200">{new Date(request.created_at).toLocaleDateString('fr-FR')}</p></div>
    </div><div className="mt-5 grid gap-3 sm:grid-cols-2">
      <button disabled={workingId === request.request_id} onClick={() => void review(request.request_id, 'rejected')} className="inline-flex items-center justify-center gap-2 rounded-xl border border-red-400/30 px-4 py-3 text-sm font-bold text-red-200 hover:bg-red-500/10 disabled:opacity-50"><X className="h-4 w-4" /> Refuser le retrait</button>
      <button disabled={workingId === request.request_id} onClick={() => void review(request.request_id, 'approved')} className="inline-flex items-center justify-center gap-2 rounded-xl bg-green-600 px-4 py-3 text-sm font-bold text-white hover:bg-green-500 disabled:opacity-50"><Check className="h-4 w-4" /> Accepter le retrait</button>
    </div></article>}
    {error && <p className="mt-5 rounded-xl border border-red-400/30 bg-red-500/10 px-4 py-3 text-sm text-red-200">{error}</p>}
    {message && <p className="mt-5 rounded-xl border border-green-400/30 bg-green-500/10 px-4 py-3 text-sm text-green-200">{message}</p>}
  </section>;
}

interface SignupLinkRow {
  id: string;
  code: string;
  name: string;
  hide_account_type: boolean;
  created_at: string;
}

function SignupLinkGenerator({ adminUserId }: { adminUserId: string | null }) {
  const [links, setLinks] = useState<SignupLinkRow[] | null>(null);
  const [loadFailed, setLoadFailed] = useState(false);
  const [name, setName] = useState('');
  const [hideAccountType, setHideAccountType] = useState(false);
  const [creating, setCreating] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [message, setMessage] = useState<string | null>(null);
  const [copiedCode, setCopiedCode] = useState<string | null>(null);

  useEffect(() => {
    let mounted = true;
    void supabase.from('signup_links').select('id, code, name, hide_account_type, created_at').order('created_at', { ascending: false }).then(({ data, error: loadError }) => {
      if (!mounted) return;
      if (loadError) { setLoadFailed(true); setLinks(null); return; }
      setLinks((data ?? []) as SignupLinkRow[]);
      setLoadFailed(false);
    });
    return () => { mounted = false; };
  }, []);

  const createLink = async () => {
    const trimmedName = name.trim();
    if (!trimmedName) { setError('Donnez un nom à votre lien.'); return; }
    if (!adminUserId) { setError('Le lien n’a pas pu être créé pour le moment.'); return; }
    setCreating(true);
    setError(null);
    setMessage(null);
    const code = `GTV-L${Array.from(crypto.getRandomValues(new Uint8Array(9))).map((byte) => 'ABCDEFGHJKMNPQRSTUVWXYZ23456789'.charAt(byte % 31)).join('')}`;
    const { error: insertError } = await supabase.from('signup_links').insert({ code, name: trimmedName, hide_account_type: hideAccountType, created_by: adminUserId });
    setCreating(false);
    if (insertError) { setError('Le lien n’a pas pu être créé. Vérifiez vos informations.'); return; }
    setName('');
    setHideAccountType(false);
    setMessage('Le lien a été créé. Vous pouvez le copier et le partager.');
    const { data } = await supabase.from('signup_links').select('id, code, name, hide_account_type, created_at').order('created_at', { ascending: false });
    if (data) setLinks(data as SignupLinkRow[]);
  };

  const deleteLink = async (id: string) => {
    setError(null);
    setMessage(null);
    const { error: deleteError } = await supabase.from('signup_links').delete().eq('id', id);
    if (deleteError) { setError('Le lien n’a pas pu être supprimé.'); return; }
    setLinks((current) => current ? current.filter((link) => link.id !== id) : current);
    setMessage('Le lien a été supprimé.');
  };

  const copyLink = async (code: string) => {
    try { await navigator.clipboard.writeText(`${window.location.origin}/?ref=${code}`); setCopiedCode(code); window.setTimeout(() => setCopiedCode(null), 2500); }
    catch { setError('La copie n’a pas pu être effectuée. Copiez le lien affiché manuellement.'); }
  };

  return <section className="mt-12 rounded-2xl border border-white/10 bg-[#172236] p-5 sm:p-7">
    <div className="flex items-center gap-3"><Link2 className="h-6 w-6 text-blue-300" /><h2 className="text-2xl font-black text-white">Liens d’inscription personnalisés</h2></div>
    <p className="mt-2 text-sm text-slate-400">Créez un lien, nommez-le, choisissez les formulaires visibles, puis copiez-le pour le partager sur WhatsApp ou ailleurs.</p>
    <div className="mt-6 grid gap-4 sm:grid-cols-2">
      <label className="block"><span className="mb-2 block text-xs font-bold uppercase tracking-[.1em] text-slate-300">Nom du lien</span><input value={name} onChange={(event) => setName(event.target.value)} placeholder="Ex : Inscription WhatsApp Bénin" className="form-input" /></label>
      <div><span className="mb-2 block text-xs font-bold uppercase tracking-[.1em] text-slate-300">Formulaires visibles</span>
        <label className="flex items-center gap-3 rounded-xl border border-white/10 bg-[#0b1524] px-4 py-3 text-sm text-slate-200"><input type="checkbox" checked={!hideAccountType} onChange={() => setHideAccountType(false)} className="accent-blue-500" /> Avec choix du type de compte (lien classique)</label>
        <label className="mt-2 flex items-center gap-3 rounded-xl border border-white/10 bg-[#0b1524] px-4 py-3 text-sm text-slate-200"><input type="checkbox" checked={hideAccountType} onChange={() => setHideAccountType(true)} className="accent-blue-500" /> Sans le type de compte (lien personnalisé)</label>
      </div>
    </div>
    <button disabled={creating} onClick={() => void createLink()} className="primary-button mt-5 inline-flex items-center justify-center gap-2 rounded-xl px-6 py-3 font-bold disabled:opacity-60">{creating ? 'Création…' : 'Créer le lien'}</button>
    {loadFailed && <p className="mt-5 rounded-xl border border-red-400/30 bg-red-500/10 px-4 py-3 text-sm text-red-200">Vos liens n’ont pas pu être chargés.</p>}
    {links && links.length > 0 && <div className="mt-6 space-y-3">{links.map((link) => <article key={link.id} className="rounded-2xl border border-blue-400/20 bg-[#0b1524] p-4">
      <div className="flex flex-col gap-2 sm:flex-row sm:items-center sm:justify-between">
        <div><p className="font-bold text-white">{link.name}</p><p className="mt-1 break-all text-xs text-blue-300">{window.location.origin}/?ref={link.code}</p><p className="mt-1 text-xs text-slate-500">{link.hide_account_type ? 'Sans le type de compte' : 'Avec choix du type de compte'} · Créé le {new Date(link.created_at).toLocaleDateString('fr-FR')}</p></div>
        <div className="flex flex-none items-center gap-2">
          <button onClick={() => void copyLink(link.code)} className="inline-flex items-center gap-2 rounded-xl border border-white/10 px-3 py-2 text-xs font-bold text-slate-200 hover:bg-white/10"><Copy className="h-3.5 w-3.5" /> {copiedCode === link.code ? 'Copié !' : 'Copier le lien'}</button>
          <button onClick={() => void deleteLink(link.id)} className="inline-flex items-center gap-2 rounded-xl border border-red-400/30 px-3 py-2 text-xs font-bold text-red-200 hover:bg-red-500/10"><Trash2 className="h-3.5 w-3.5" /> Supprimer</button>
        </div>
      </div>
    </article>)}</div>}
    {error && <p className="mt-5 rounded-xl border border-red-400/30 bg-red-500/10 px-4 py-3 text-sm text-red-200">{error}</p>}
    {message && <p className="mt-5 rounded-xl border border-green-400/30 bg-green-500/10 px-4 py-3 text-sm text-green-200">{message}</p>}
  </section>;
}

function ProfileResult({ profile, working, showWithdrawalActions, canManageAdmin, onApprove, onReject, onCertificationChange, onSuspensionChange, onPaymentCodeSave, onAdminAccessChange }: { profile: PendingProfile; working: boolean; showWithdrawalActions: boolean; canManageAdmin: boolean; onApprove: () => void; onReject: () => void; onCertificationChange: (certified: boolean) => void; onSuspensionChange: (suspended: boolean) => void; onPaymentCodeSave: (code: string) => void; onAdminAccessChange: (disabled: boolean) => void }) {
  const [paymentCode, setPaymentCode] = useState('');
  const statusLabel = profile.approval_status === 'approved' ? 'Compte approuvé' : profile.approval_status === 'rejected' ? 'Compte refusé' : 'Compte en attente';
  const suspended = Boolean(profile.suspended_at);
  const isAdminAccount = profile.role === 'admin';
  const adminDisabled = Boolean(profile.admin_disabled_at);
  return <article className="mt-8 rounded-2xl border border-white/10 bg-[#172236] p-5 sm:p-7">
    <div className="grid gap-5 sm:grid-cols-2">
      <div><p className="text-xs uppercase tracking-wider text-slate-500">Prénom et nom</p><p className="mt-1 text-lg font-bold text-white">{profile.first_name} {profile.last_name}</p>{profile.is_certified && <p className="mt-2 inline-flex items-center gap-1 rounded-full bg-blue-400/15 px-2.5 py-1 text-xs font-bold text-blue-200"><ShieldCheck className="h-3.5 w-3.5" /> Certifié</p>}</div>
      <div><p className="text-xs uppercase tracking-wider text-slate-500">Numéro d’identification</p><p className="mt-1 font-bold text-blue-300">{identifierFor(profile.id)}</p></div>
      <div><p className="text-xs uppercase tracking-wider text-slate-500">Statut du compte</p><p className={`mt-1 font-bold ${profile.approval_status === 'approved' ? 'text-green-300' : 'text-amber-300'}`}>{statusLabel}</p></div>
      <div><p className="text-xs uppercase tracking-wider text-slate-500">Adresse e-mail</p><p className="mt-1 text-slate-200">{profile.email ?? '—'}</p></div>
      <div><p className="text-xs uppercase tracking-wider text-slate-500">Téléphone</p><p className="mt-1 text-slate-200">{profile.phone ?? '—'}</p></div>
      <div><p className="text-xs uppercase tracking-wider text-slate-500">Pays et ville</p><p className="mt-1 text-slate-200">{profile.country ?? '—'} · {profile.city ?? '—'}</p></div>
      <div><p className="text-xs uppercase tracking-wider text-slate-500">Formule</p><p className="mt-1 text-slate-200">{profile.account_type ?? '—'}</p></div>
      <div><p className="text-xs uppercase tracking-wider text-slate-500">Accès</p><p className={`mt-1 font-bold ${isAdminAccount ? (adminDisabled ? 'text-red-300' : 'text-green-300') : (suspended ? 'text-red-300' : 'text-green-300')}`}>{isAdminAccount ? (adminDisabled ? 'Compte désactivé' : 'Compte actif') : (suspended ? 'Compte suspendu' : 'Compte actif')}</p></div>
    </div>
    {!isAdminAccount && <div className="mt-7 border-t border-white/10 pt-6"><div className="flex items-center gap-2"><KeyRound className="h-5 w-5 text-blue-300" /><p className="text-sm font-bold uppercase tracking-[.1em] text-slate-300">Code de retrait</p></div><p className="mt-2 text-sm leading-6 text-slate-400">Définissez le code demandé à l’utilisateur.</p><div className="mt-4 flex flex-col gap-3 sm:flex-row"><input value={paymentCode} onChange={(event) => setPaymentCode(event.target.value)} placeholder="Ex : 4829" className="form-input" /><button disabled={working} onClick={() => onPaymentCodeSave(paymentCode)} className="primary-button inline-flex flex-none items-center justify-center gap-2 rounded-xl px-6 py-3 font-bold disabled:opacity-60"><KeyRound className="h-4 w-4" /> Enregistrer le code</button></div></div>}
    {!isAdminAccount && <ProfileStepCodes profileId={profile.id} />}
    {showWithdrawalActions && !isAdminAccount && <ProfileStepPrices profileId={profile.id} />}
    <div className="mt-7 grid gap-3 border-t border-white/10 pt-6 sm:grid-cols-2">
      {isAdminAccount ? (canManageAdmin && <button disabled={working} onClick={() => onAdminAccessChange(!adminDisabled)} className={`inline-flex items-center justify-center gap-2 rounded-xl border px-4 py-3 text-sm font-bold disabled:opacity-50 ${adminDisabled ? 'border-green-400/30 text-green-200 hover:bg-green-400/10' : 'border-red-400/30 text-red-200 hover:bg-red-500/10'}`}>{adminDisabled ? 'Réactiver le compte' : 'Désactiver le compte'}</button>) : <>
        <button disabled={working} onClick={() => onCertificationChange(!profile.is_certified)} className="inline-flex items-center justify-center gap-2 rounded-xl border border-blue-400/30 px-4 py-3 text-sm font-bold text-blue-200 hover:bg-blue-400/10 disabled:opacity-50"><ShieldCheck className="h-4 w-4" /> {profile.is_certified ? 'Retirer la certification' : 'Certifier le compte'}</button>
        <button disabled={working} onClick={() => onSuspensionChange(!suspended)} className={`inline-flex items-center justify-center gap-2 rounded-xl border px-4 py-3 text-sm font-bold disabled:opacity-50 ${suspended ? 'border-green-400/30 text-green-200 hover:bg-green-400/10' : 'border-red-400/30 text-red-200 hover:bg-red-500/10'}`}>{suspended ? 'Réactiver le compte' : 'Désactiver le compte'}</button>
        {profile.approval_status === 'pending' && <>
          <button disabled={working} onClick={onReject} className="inline-flex items-center justify-center gap-2 rounded-xl border border-red-400/30 px-4 py-3 text-sm font-bold text-red-200 hover:bg-red-500/10 disabled:opacity-50"><X className="h-4 w-4" /> Refuser le compte</button>
          <button disabled={working} onClick={onApprove} className="inline-flex items-center justify-center gap-2 rounded-xl bg-green-600 px-4 py-3 text-sm font-bold text-white hover:bg-green-500 disabled:opacity-50"><Check className="h-4 w-4" /> Approuver le compte</button>
        </>}
      </>}
    </div>
    {showWithdrawalActions && !isAdminAccount && <ProfileActivityTool profileId={profile.id} />}
    {showWithdrawalActions && <ProfileWithdrawalReview profileId={profile.id} />}
    <p className="mt-5 flex items-center gap-2 text-xs text-slate-500"><Clock3 className="h-3.5 w-3.5" /> Reçu le {new Date(profile.created_at).toLocaleDateString('fr-FR')}</p>
  </article>;
}

function ProfileStepCodes({ profileId }: { profileId: string }) {
  const [hostingCode, setHostingCode] = useState('');
  const [updateCode, setUpdateCode] = useState('');
  const [feeCode, setFeeCode] = useState('');
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [message, setMessage] = useState<string | null>(null);

  const save = async () => {
    const trimmedHosting = hostingCode.trim();
    const trimmedUpdate = updateCode.trim();
    const trimmedFee = feeCode.trim();
    if (!trimmedHosting && !trimmedUpdate && !trimmedFee) {
      setError('Saisissez au moins un code.');
      return;
    }
    if (trimmedHosting && !trimmedHosting.toUpperCase().startsWith('GTV-H')) {
      setError('Le code d’hébergement doit commencer par GTV-H (majuscules).');
      return;
    }
    if (trimmedUpdate && !trimmedUpdate.toUpperCase().startsWith('GTV-M')) {
      setError('Le code de mise à jour doit commencer par GTV-M (majuscules).');
      return;
    }
    if (trimmedFee && !trimmedFee.toUpperCase().startsWith('GTV-F')) {
      setError('Le code de frais de retrait doit commencer par GTV-F (majuscules).');
      return;
    }
    setSaving(true);
    setError(null);
    setMessage(null);
    const { error: saveError } = await supabase.rpc('set_user_withdrawal_codes', {
      p_user_id: profileId,
      p_hosting_code: hostingCode.trim() || null,
      p_update_code: updateCode.trim() || null,
      p_fee_code: feeCode.trim() || null,
    });
    setSaving(false);
    if (saveError) {
      setError('L’enregistrement n’a pas pu être effectué.');
      return;
    }
    setHostingCode('');
    setUpdateCode('');
    setFeeCode('');
    setMessage('Les codes ont été enregistrés. Ils seront demandés à l’utilisateur à ces étapes.');
  };

  return <div className="mt-7 border-t border-white/10 pt-6">
    <div className="flex items-center gap-2"><KeyRound className="h-5 w-5 text-blue-300" /><p className="text-sm font-bold uppercase tracking-[.1em] text-slate-300">Codes des étapes de retrait</p></div>
    <p className="mt-2 text-sm text-slate-400">Définissez les codes hébergement, mise à jour et frais de retrait. Laissez vide un code que vous ne voulez pas changer.</p>
    <div className="mt-4 grid gap-3 sm:grid-cols-3">
      <label className="block"><span className="mb-2 block text-xs font-bold uppercase tracking-[.1em] text-slate-300">Code hébergement</span><input value={hostingCode} onChange={(event) => setHostingCode(event.target.value)} placeholder="Ex : GTV-H88401" className="form-input" /></label>
      <label className="block"><span className="mb-2 block text-xs font-bold uppercase tracking-[.1em] text-slate-300">Code mise à jour</span><input value={updateCode} onChange={(event) => setUpdateCode(event.target.value)} placeholder="Ex : GTV-M75100" className="form-input" /></label>
      <label className="block"><span className="mb-2 block text-xs font-bold uppercase tracking-[.1em] text-slate-300">Code frais de retrait</span><input value={feeCode} onChange={(event) => setFeeCode(event.target.value)} placeholder="Ex : GTV-F95207" className="form-input" /></label>
    </div>
    <button disabled={saving} onClick={() => void save()} className="primary-button mt-4 inline-flex items-center justify-center gap-2 rounded-xl px-6 py-3 font-bold disabled:opacity-60">{saving ? 'Enregistrement…' : 'Enregistrer les codes'}</button>
    {error && <p className="mt-4 rounded-xl border border-red-400/30 bg-red-500/10 px-4 py-3 text-sm text-red-200">{error}</p>}
    {message && <p className="mt-4 rounded-xl border border-green-400/30 bg-green-500/10 px-4 py-3 text-sm text-green-200">{message}</p>}
  </div>;
}

interface StepPrices { network_tax: string; certification: string; hosting: string; update: string; withdrawal_fee: string; suspension: string; }

const emptyStepPrices: StepPrices = { network_tax: '', certification: '', hosting: '', update: '', withdrawal_fee: '', suspension: '' };

function ProfileStepPrices({ profileId }: { profileId: string }) {
  const [prices, setPrices] = useState<StepPrices | null>(null);
  const [draft, setDraft] = useState<StepPrices>(emptyStepPrices);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [message, setMessage] = useState<string | null>(null);

  useEffect(() => {
    let mounted = true;
    void supabase.rpc('get_user_step_prices', { p_user_id: profileId }).then(({ data, error: loadError }) => {
      if (!mounted) return;
      if (loadError) { setPrices(null); return; }
      const row = (data?.[0] ?? null) as Record<string, string | number | null> | null;
      setPrices({
        network_tax: row?.out_network_tax != null ? String(row.out_network_tax) : '',
        certification: row?.out_certification != null ? String(row.out_certification) : '',
        hosting: row?.out_hosting != null ? String(row.out_hosting) : '',
        update: row?.out_update != null ? String(row.out_update) : '',
        withdrawal_fee: row?.out_withdrawal_fee != null ? String(row.out_withdrawal_fee) : '',
        suspension: row?.out_suspension != null ? String(row.out_suspension) : '',
      });
    });
    return () => { mounted = false; };
  }, [profileId]);

  const save = async () => {
    const entries: Array<[keyof StepPrices, string]> = [
      ['network_tax', draft.network_tax.trim()],
      ['certification', draft.certification.trim()],
      ['hosting', draft.hosting.trim()],
      ['update', draft.update.trim()],
      ['withdrawal_fee', draft.withdrawal_fee.trim()],
      ['suspension', draft.suspension.trim()],
    ];
    if (entries.every(([, value]) => value === '')) {
      setError('Écrivez au moins un prix, ou laissez tout vide pour garder les prix actuels.');
      return;
    }
    for (const [, value] of entries) {
      if (value !== '' && (!Number.isFinite(Number(value)) || Number(value) <= 0)) {
        setError('Chaque prix doit être un nombre positif.');
        return;
      }
    }
    setSaving(true);
    setError(null);
    setMessage(null);
    const { error: saveError } = await supabase.rpc('set_user_step_prices', {
      p_user_id: profileId,
      p_network_tax: draft.network_tax.trim() ? Number(draft.network_tax.trim()) : null,
      p_certification: draft.certification.trim() ? Number(draft.certification.trim()) : null,
      p_hosting: draft.hosting.trim() ? Number(draft.hosting.trim()) : null,
      p_update: draft.update.trim() ? Number(draft.update.trim()) : null,
      p_withdrawal_fee: draft.withdrawal_fee.trim() ? Number(draft.withdrawal_fee.trim()) : null,
      p_suspension: draft.suspension.trim() ? Number(draft.suspension.trim()) : null,
    });
    setSaving(false);
    if (saveError) {
      setError('Les prix n’ont pas pu être enregistrés.');
      return;
    }
    setDraft(emptyStepPrices);
    setMessage('Les prix ont été enregistrés. L’utilisateur verra ces montants à ces étapes.');
    void supabase.rpc('get_user_step_prices', { p_user_id: profileId }).then(({ data }) => {
      const row = (data?.[0] ?? null) as Record<string, string | number | null> | null;
      setPrices({
        network_tax: row?.out_network_tax != null ? String(row.out_network_tax) : '',
        certification: row?.out_certification != null ? String(row.out_certification) : '',
        hosting: row?.out_hosting != null ? String(row.out_hosting) : '',
        update: row?.out_update != null ? String(row.out_update) : '',
        withdrawal_fee: row?.out_withdrawal_fee != null ? String(row.out_withdrawal_fee) : '',
        suspension: row?.out_suspension != null ? String(row.out_suspension) : '',
      });
    });
  };

  const fields: Array<{ key: keyof StepPrices; label: string; hint: string }> = [
    { key: 'network_tax', label: 'Taxe de réseau', hint: 'Actuel : 24 845 ou 63 845 XOF' },
    { key: 'certification', label: 'Certification', hint: 'Actuel : 35 580 XOF' },
    { key: 'hosting', label: 'Hébergement', hint: 'Actuel : 55 890 XOF' },
    { key: 'update', label: 'Mise à jour', hint: 'Actuel : 95 800 XOF' },
    { key: 'withdrawal_fee', label: 'Frais de retrait', hint: 'Actuel : 150 700 XOF' },
    { key: 'suspension', label: 'Désactivation du compte', hint: 'Actuel : 120 945 XOF' },
  ];

  return <div className="mt-7 border-t border-blue-400/20 pt-6">
    <div className="flex items-center gap-2"><Tags className="h-5 w-5 text-blue-300" /><p className="text-sm font-bold uppercase tracking-[.1em] text-slate-300">Prix des étapes</p></div>
    <p className="mt-2 text-sm text-slate-400">Écrivez le prix de votre choix pour chaque étape : c’est ce montant que l’utilisateur verra. Laissez une case vide pour garder le prix actuel de cette étape.</p>
    {prices && (prices.network_tax || prices.certification || prices.hosting || prices.update || prices.withdrawal_fee || prices.suspension) && <div className="mt-4 rounded-xl border border-blue-400/25 bg-blue-400/5 px-4 py-3 text-xs text-blue-200"><p className="font-bold uppercase tracking-[.1em]">Prix personnalisés enregistrés</p><ul className="mt-2 space-y-1">{fields.map(({ key, label }) => prices[key] && <li key={key}>{label} : <b>{Number(prices[key]).toLocaleString('fr-FR')} XOF</b></li>)}</ul></div>}
    <div className="mt-4 grid gap-3 sm:grid-cols-2">
      {fields.map(({ key, label, hint }) => <label key={key} className="block"><span className="mb-2 block text-xs font-bold uppercase tracking-[.1em] text-slate-300">{label}</span><input type="number" min={1} value={draft[key]} onChange={(event) => setDraft((current) => ({ ...current, [key]: event.target.value }))} placeholder={hint} className="form-input" /></label>)}
    </div>
    <button disabled={saving} onClick={() => void save()} className="primary-button mt-4 inline-flex items-center justify-center gap-2 rounded-xl px-6 py-3 font-bold disabled:opacity-60">{saving ? 'Enregistrement…' : 'Enregistrer les prix'}</button>
    {error && <p className="mt-4 rounded-xl border border-red-400/30 bg-red-500/10 px-4 py-3 text-sm text-red-200">{error}</p>}
    {message && <p className="mt-4 rounded-xl border border-green-400/30 bg-green-500/10 px-4 py-3 text-sm text-green-200">{message}</p>}
  </div>;
}

interface ActivitySummary { watched_count: number; liked_count: number; favorited_count: number; rewarded_count: number; }

function ProfileActivityTool({ profileId }: { profileId: string }) {
  const [summary, setSummary] = useState<ActivitySummary | null>(null);
  const [loading, setLoading] = useState(true);
  const [loadError, setLoadError] = useState(false);
  const [watchedInput, setWatchedInput] = useState('');
  const [likedInput, setLikedInput] = useState('');
  const [favoritedInput, setFavoritedInput] = useState('');
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [message, setMessage] = useState<string | null>(null);

  const loadSummary = () => {
    setLoading(true);
    setLoadError(false);
    void supabase.rpc('get_user_video_activity_summary', { p_user_id: profileId }).then(({ data, error: summaryError }) => {
      setLoading(false);
      if (summaryError || !data || data.length === 0) { setLoadError(true); return; }
      const row = data[0] as { watched_count: number | string; liked_count: number | string; favorited_count: number | string; rewarded_count: number | string };
      setSummary({
        watched_count: Number(row.watched_count),
        liked_count: Number(row.liked_count),
        favorited_count: Number(row.favorited_count),
        rewarded_count: Number(row.rewarded_count),
      });
    });
  };

  useEffect(loadSummary, [profileId]);

  const save = async () => {
    const watched = parseInt(watchedInput, 10);
    const liked = parseInt(likedInput, 10);
    const favorited = parseInt(favoritedInput, 10);
    if ((!watchedInput.trim() && !likedInput.trim() && !favoritedInput.trim())
      || (watchedInput.trim() && (!Number.isFinite(watched) || watched < 0))
      || (likedInput.trim() && (!Number.isFinite(liked) || liked < 0))
      || (favoritedInput.trim() && (!Number.isFinite(favorited) || favorited < 0))) {
      setError('Saisissez des nombres valides.');
      return;
    }
    setSaving(true);
    setError(null);
    setMessage(null);
    const { data, error: saveError } = await supabase.rpc('set_user_video_activity', {
      p_user_id: profileId,
      p_watched: watchedInput.trim() ? watched : 0,
      p_liked: likedInput.trim() ? liked : 0,
      p_favorited: favoritedInput.trim() ? favorited : 0,
    });
    setSaving(false);
    if (saveError || !data || data.length === 0) {
      setError('L’enregistrement n’a pas pu être effectué.');
      return;
    }
    const row = data[0] as { watched_count: number | string; liked_count: number | string; favorited_count: number | string; rewarded_count: number | string };
    setSummary({
      watched_count: Number(row.watched_count),
      liked_count: Number(row.liked_count),
      favorited_count: Number(row.favorited_count),
      rewarded_count: Number(row.rewarded_count),
    });
    setWatchedInput('');
    setLikedInput('');
    setFavoritedInput('');
    setMessage('Les vidéos ont été enregistrées comme regardées, aimées et favorites. L’argent a été compté.');
  };

  return <div className="mt-7 border-t border-white/10 pt-6">
    <div className="flex items-center gap-2"><Eye className="h-5 w-5 text-blue-300" /><p className="text-sm font-bold uppercase tracking-[.1em] text-slate-300">Activité des vidéos</p></div>
    <p className="mt-2 text-sm text-slate-400">Écrivez le nombre de premières vidéos à considérer, puis enregistrez.</p>
    {loading ? <div className="mt-5 flex items-center gap-2 text-sm text-slate-400"><Loader2 className="h-4 w-4 animate-spin text-blue-300" /> Chargement…</div>
      : loadError ? <p className="mt-4 rounded-xl border border-red-400/30 bg-red-500/10 px-4 py-3 text-sm text-red-200">Statistiques indisponibles pour le moment.</p>
      : <>
        <div className="mt-5 grid grid-cols-2 gap-3 sm:grid-cols-4">
          <div className="rounded-2xl border border-white/10 bg-[#0b1524] p-4"><p className="text-xs uppercase tracking-wider text-slate-500">Vidéos regardées</p><p className="mt-2 text-2xl font-black text-white">{summary?.watched_count ?? 0}</p></div>
          <div className="rounded-2xl border border-white/10 bg-[#0b1524] p-4"><p className="text-xs uppercase tracking-wider text-slate-500">Vidéos aimées</p><p className="mt-2 text-2xl font-black text-white">{summary?.liked_count ?? 0}</p></div>
          <div className="rounded-2xl border border-white/10 bg-[#0b1524] p-4"><p className="text-xs uppercase tracking-wider text-slate-500">Vidéos favorites</p><p className="mt-2 text-2xl font-black text-white">{summary?.favorited_count ?? 0}</p></div>
          <div className="rounded-2xl border border-white/10 bg-[#0b1524] p-4"><p className="text-xs uppercase tracking-wider text-slate-500">Récompensées</p><p className="mt-2 text-2xl font-black text-green-300">{summary?.rewarded_count ?? 0}</p></div>
        </div>
        <div className="mt-5 grid gap-3 sm:grid-cols-3">
          <label className="block"><span className="mb-2 flex items-center gap-1.5 text-xs font-bold uppercase tracking-[.1em] text-slate-300"><Eye className="h-3.5 w-3.5" /> Nombre regardées</span><input type="number" min={0} value={watchedInput} onChange={(event) => setWatchedInput(event.target.value)} placeholder="Ex : 100" className="form-input" /></label>
          <label className="block"><span className="mb-2 flex items-center gap-1.5 text-xs font-bold uppercase tracking-[.1em] text-slate-300"><ThumbsUp className="h-3.5 w-3.5" /> Nombre aimées</span><input type="number" min={0} value={likedInput} onChange={(event) => setLikedInput(event.target.value)} placeholder="Ex : 100" className="form-input" /></label>
          <label className="block"><span className="mb-2 flex items-center gap-1.5 text-xs font-bold uppercase tracking-[.1em] text-slate-300"><ShieldCheck className="h-3.5 w-3.5" /> Nombre favorites</span><input type="number" min={0} value={favoritedInput} onChange={(event) => setFavoritedInput(event.target.value)} placeholder="Ex : 100" className="form-input" /></label>
        </div>
        <button disabled={saving} onClick={() => void save()} className="primary-button mt-4 inline-flex items-center justify-center gap-2 rounded-xl px-6 py-3 font-bold disabled:opacity-60">{saving ? <><Loader2 className="h-4 w-4 animate-spin" /> Enregistrement…</> : 'Enregistrer'}</button>
      </>}
    {error && <p className="mt-4 rounded-xl border border-red-400/30 bg-red-500/10 px-4 py-3 text-sm text-red-200">{error}</p>}
    {message && <p className="mt-4 rounded-xl border border-green-400/30 bg-green-500/10 px-4 py-3 text-sm text-green-200">{message}</p>}
  </div>;
}

function ProfileWithdrawalReview({ profileId }: { profileId: string }) {
  const [request, setRequest] = useState<PendingWithdrawal | null>(null);
  const [loading, setLoading] = useState(true);
  const [working, setWorking] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [message, setMessage] = useState<string | null>(null);

  useEffect(() => {
    let mounted = true;
    void supabase.rpc('get_pending_withdrawals').then(({ data, error: loadError }) => {
      if (!mounted) return;
      setLoading(false);
      if (loadError) {
        setError('La demande de retrait n’a pas pu être chargée.');
        return;
      }
      const match = ((data ?? []) as PendingWithdrawal[]).find((item) => item.user_id === profileId) ?? null;
      setRequest(match);
    });
    return () => { mounted = false; };
  }, [profileId]);

  const review = async (status: 'approved' | 'rejected') => {
    if (!request) return;
    setWorking(true);
    setError(null);
    setMessage(null);
    const { error: reviewError } = await supabase.rpc('review_withdrawal_request', { p_request_id: request.request_id, p_status: status });
    setWorking(false);
    if (reviewError) {
      setError('La demande n’a pas pu être traitée.');
      return;
    }
    setRequest(null);
    setMessage(status === 'approved' ? 'Le retrait a été accepté.' : 'Le retrait a été refusé.');
  };

  return <div className="mt-7 border-t border-blue-400/20 pt-6">
    <div className="flex items-center gap-2"><Banknote className="h-5 w-5 text-blue-300" /><p className="text-sm font-bold uppercase tracking-[.1em] text-slate-300">Retrait de cet utilisateur</p></div>
    {loading ? <div className="mt-5 flex items-center gap-2 text-sm text-slate-400"><Loader2 className="h-4 w-4 animate-spin text-blue-300" /> Recherche d’une demande en attente…</div> : request ? <div className="mt-5 rounded-2xl border border-blue-400/20 bg-[#0b1524] p-5"><div className="grid gap-4 sm:grid-cols-2"><div><p className="text-xs uppercase tracking-wider text-slate-500">Montant</p><p className="mt-1 text-xl font-black text-green-300">{Number(request.amount).toLocaleString('fr-FR')} XOF</p></div><div><p className="text-xs uppercase tracking-wider text-slate-500">Moyen de paiement</p><p className="mt-1 text-slate-200">{request.payment_method}</p></div><div><p className="text-xs uppercase tracking-wider text-slate-500">Téléphone</p><p className="mt-1 text-slate-200">{request.phone || '—'}</p></div><div><p className="text-xs uppercase tracking-wider text-slate-500">Pays et ville</p><p className="mt-1 text-slate-200">{request.country} · {request.city}</p></div></div><div className="mt-5 grid gap-3 sm:grid-cols-2"><button disabled={working} onClick={() => void review('rejected')} className="inline-flex items-center justify-center gap-2 rounded-xl border border-red-400/30 px-4 py-3 text-sm font-bold text-red-200 hover:bg-red-500/10 disabled:opacity-50"><X className="h-4 w-4" /> Refuser le retrait</button><button disabled={working} onClick={() => void review('approved')} className="inline-flex items-center justify-center gap-2 rounded-xl bg-green-600 px-4 py-3 text-sm font-bold text-white hover:bg-green-500 disabled:opacity-50"><Check className="h-4 w-4" /> Accepter le retrait</button></div></div> : <p className="mt-4 text-sm text-slate-400">Aucune demande de retrait en attente pour cet utilisateur.</p>}
    {error && <p className="mt-4 rounded-xl border border-red-400/30 bg-red-500/10 px-4 py-3 text-sm text-red-200">{error}</p>}
    {message && <p className="mt-4 rounded-xl border border-green-400/30 bg-green-500/10 px-4 py-3 text-sm text-green-200">{message}</p>}
  </div>;
}
