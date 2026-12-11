'use client';

import Link from 'next/link';
import { useRouter } from 'next/navigation';
import { useEffect, useState } from 'react';

import { ApiError } from '@smomo/api-client';

import { LoadingOverlay } from '@/components/LoadingSpinner';
import { PasswordInput } from '@/components/PasswordInput';
import { rememberTourRole } from '@/components/tour/Tour';
import { CheckIcon, Field } from '@/components/ui';
import { track } from '@/lib/analytics';
import { api } from '@/lib/api';
import { createClient } from '@/lib/supabase/client';

const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const PRO_NEXT = '/app/studio';

type Role = 'client' | 'pro';

/** Turns a Supabase auth error into something a person can act on. */
function friendlyAuthError(message: string): string {
  if (/password/i.test(message)) return message;
  if (/rate limit|too many/i.test(message)) return 'Too many attempts just now. Please wait a minute and try again.';
  if (/invalid.*email|email.*invalid/i.test(message)) return 'That email address doesn’t look right. Check it and try again.';
  if (/signups? (are )?(not allowed|disabled)/i.test(message)) return 'Sign-ups are paused right now. Please try again later.';
  return message;
}

export default function RegisterPage() {
  const router = useRouter();
  const [role, setRole] = useState<Role>('client');
  const [firstName, setFirstName] = useState('');
  const [lastName, setLastName] = useState('');
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [error, setError] = useState<string>();
  const [loading, setLoading] = useState(false);
  const [next, setNext] = useState<string | null>(null);
  const [tried, setTried] = useState(false);
  // The email an account has already been created (or signed in) for during this visit.
  // Lets a retry after a failed profile save continue instead of signing up again.
  const [readyEmail, setReadyEmail] = useState<string | null>(null);

  useEffect(() => {
    const q = new URLSearchParams(window.location.search);
    const n = q.get('next');
    const asPro = q.get('as') === 'pro' || !!n?.startsWith(PRO_NEXT);
    setNext(n);
    if (asPro) setRole('pro');

    // Someone who is already signed in and has an account with a name doesn't need this page.
    (async () => {
      const { data } = await createClient().auth.getSession();
      if (!data.session) return;
      try {
        const me = await api.me.get();
        if (me.profile?.first_name) router.replace(n || (asPro ? PRO_NEXT : '/app'));
      } catch {
        /* not reachable or not signed in: just show the form */
      }
    })();
  }, [router]);

  // Per-field errors, shown once the person has tried to continue.
  const errors = {
    firstName: firstName.trim().length < 2 ? 'Enter your first name' : null,
    lastName: lastName.trim().length < 2 ? 'Enter your last name' : null,
    email: !EMAIL_RE.test(email.trim()) ? 'Enter a valid email address' : null,
    password: password.length < 6 ? 'Use at least 6 characters' : null,
  };
  const formOk = Object.values(errors).every((v) => !v);

  const destination = next || (role === 'pro' ? PRO_NEXT : '/app');

  /** Creates the account, or continues one a previous attempt already created. */
  const ensureAccount = async (): Promise<boolean> => {
    const addr = email.trim();
    if (readyEmail === addr) return true;
    const supabase = createClient();

    // A different person may still be signed in on this device; never write to their profile.
    await supabase.auth.signOut();

    const { data, error: signErr } = await supabase.auth.signUp({ email: addr, password });
    if (!signErr) {
      track('Signed Up', {});
      if (!data.session) {
        setError('Almost there: we’ve emailed you a link to confirm your address. Open it, then log in to finish.');
        return false;
      }
      setReadyEmail(addr);
      return true;
    }

    if (/registered|exists/i.test(signErr.message)) {
      // Most likely an earlier attempt created the account but stopped before saving the name.
      // If the password matches, carry on from where it stopped.
      const { error: inErr } = await supabase.auth.signInWithPassword({ email: addr, password });
      if (!inErr) {
        setReadyEmail(addr);
        return true;
      }
      setError('That email already has an account, and the password doesn’t match it.');
      return false;
    }

    setError(friendlyAuthError(signErr.message));
    return false;
  };

  /**
   * One screen: the account and a name. Mobile number, nationality, ID and home address are
   * asked on Profile, which a new account is sent to next; the guided tour opens after that.
   */
  const onSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    setTried(true);
    if (!formOk) return;

    setError(undefined);
    setLoading(true);
    try {
      if (!(await ensureAccount())) return;

      await api.me.updateProfile({
        first_name: firstName.trim(),
        last_name: lastName.trim(),
        full_name: `${firstName.trim()} ${lastName.trim()}`.trim(),
      });

      rememberTourRole(role);
      router.push(`/app/profile?welcome=1&next=${encodeURIComponent(destination)}`);
      router.refresh();
    } catch (err) {
      const msg =
        err instanceof ApiError
          ? err.status === 401
            ? 'Your session expired. Please log in to finish setting up your account.'
            : err.message
          : 'We couldn’t reach SMOMO. Check your connection and try again. Your details are still here.';
      setError(msg);
    } finally {
      setLoading(false);
    }
  };

  const loginHref = `/login?next=${encodeURIComponent(destination)}`;

  return (
    <div>
      {loading ? <LoadingOverlay label="Creating your account…" /> : null}
      <p className="kicker">{role === 'pro' ? 'Join as a pro' : 'Join SMOMO'}</p>
      <h1 className="mt-3 text-5xl">Create your account</h1>
      <p className="mt-3 text-text-muted">
        {role === 'pro'
          ? 'Create your account, then build your studio. It takes about a minute.'
          : 'It takes about a minute. You can add the rest of your details after.'}
      </p>
      <hr className="hr my-7" />

      {error ? (
        <p className="mb-5 rounded-2xl bg-danger/10 px-4 py-3 text-sm text-danger" role="alert">
          {error}{' '}
          {/already has an account/.test(error) ? (
            <Link href={loginHref} className="font-medium underline underline-offset-4">
              Log in
            </Link>
          ) : null}
        </p>
      ) : null}

      <form onSubmit={onSubmit} className="space-y-5" noValidate>
        <div className="field">
          <span className="font-medium text-text">I’m joining as</span>
          <div role="radiogroup" aria-label="I’m joining as" className="segmented">
            {(
              [
                ['client', 'Looking for a pro'],
                ['pro', 'A beauty pro'],
              ] as const
            ).map(([v, l]) => (
              <button key={v} type="button" role="radio" aria-checked={role === v} onClick={() => setRole(v)}>
                {l}
              </button>
            ))}
          </div>
        </div>
        <div className="grid grid-cols-2 gap-3">
          <Field label="First name" error={tried ? errors.firstName : null}>
            <input className="input" value={firstName} onChange={(e) => setFirstName(e.target.value)} autoComplete="given-name" aria-invalid={(tried && !!errors.firstName) || undefined} />
          </Field>
          <Field label="Last name" error={tried ? errors.lastName : null}>
            <input className="input" value={lastName} onChange={(e) => setLastName(e.target.value)} autoComplete="family-name" aria-invalid={(tried && !!errors.lastName) || undefined} />
          </Field>
        </div>
        <Field label="Email" error={tried ? errors.email : null}>
          <input type="email" inputMode="email" className="input" value={email} onChange={(e) => setEmail(e.target.value)} autoComplete="email" placeholder="you@example.com" aria-invalid={(tried && !!errors.email) || undefined} />
        </Field>
        <Field
          label="Create a password"
          error={tried ? errors.password : null}
          hint={
            password.length >= 6 ? (
              <span className="inline-flex items-center gap-1.5 text-success">
                <CheckIcon size={14} /> Looks good
              </span>
            ) : (
              'At least 6 characters'
            )
          }
        >
          <PasswordInput value={password} onChange={setPassword} autoComplete="new-password" invalid={tried && !!errors.password} />
        </Field>
        <button type="submit" disabled={loading} className="btn btn-primary btn-block min-h-[52px]">
          {loading ? 'Creating account…' : readyEmail ? 'Save and continue' : 'Create account'}
        </button>
      </form>

      <p className="mt-6 text-center text-sm text-text-muted">
        Already have an account?{' '}
        <Link href={loginHref} className="font-medium text-primary-700 underline-offset-4 hover:underline">
          Log in
        </Link>
      </p>
    </div>
  );
}
