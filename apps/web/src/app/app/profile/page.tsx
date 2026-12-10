'use client';

import { faBriefcase } from '@fortawesome/free-solid-svg-icons';
import { useMutation, useQueryClient } from '@tanstack/react-query';
import Link from 'next/link';
import { useRouter, useSearchParams } from 'next/navigation';
import { Suspense, useEffect, useState } from 'react';

import { ApiError } from '@smomo/api-client';
import {
  COUNTRIES,
  DEFAULT_NATIONALITY,
  NATIONALITIES,
  countryFromE164,
  isNationalityCode,
  nationalityName,
  normalizeIdNumber,
  toE164,
  validatePassport,
  validateSaId,
  type CountryCode,
} from '@smomo/shared';

import { Icon } from '@/components/Icon';
import { AddressField } from '@/components/location/AddressField';
import { PhoneInput } from '@/components/PhoneInput';
import { queueTour } from '@/components/tour/Tour';
import { Avatar, Card, CheckIcon, Field, Stars } from '@/components/ui';
import { api } from '@/lib/api';
import { createClient } from '@/lib/supabase/client';
import { uploadImage } from '@/lib/upload';
import { useMe } from '@/lib/use-me';

const inputCls = 'input';

/** Only a path on this site, so `?next=` can't send someone elsewhere after sign-up. */
function safeNext(n: string | null): string {
  return n && n.startsWith('/') && !n.startsWith('//') ? n : '/app';
}

/** `useSearchParams` needs a Suspense boundary above it for the static build. */
export default function ProfilePage() {
  return (
    <Suspense fallback={<p className="text-text-muted">Loading…</p>}>
      <Profile />
    </Suspense>
  );
}

/** An error the form shows under one field rather than at the bottom. */
class FieldError extends Error {
  constructor(
    readonly field: 'phone' | 'idNumber',
    message: string,
  ) {
    super(message);
  }
}

function Profile() {
  const me = useMe();
  const qc = useQueryClient();
  const router = useRouter();
  const params = useSearchParams();
  const profile = me.data?.profile;
  const identity = me.data?.identity ?? null;
  const isPractitioner = !!profile?.is_practitioner;
  const isAdmin = !!profile?.is_admin;

  // A new account lands here straight from sign-up to add the rest of its details.
  const welcome = params.get('welcome') === '1';
  const next = safeNext(params.get('next'));

  const [firstName, setFirstName] = useState('');
  const [lastName, setLastName] = useState('');
  const [phoneCountry, setPhoneCountry] = useState<CountryCode>('ZA');
  const [phone, setPhone] = useState('');
  const [whatsapp, setWhatsapp] = useState('');
  const [homeAddress, setHomeAddress] = useState('');
  const [nationality, setNationality] = useState(DEFAULT_NATIONALITY);
  const [idNumber, setIdNumber] = useState('');
  const [error, setError] = useState<string>();
  const [fieldErrors, setFieldErrors] = useState<{ phone?: string; idNumber?: string }>({});
  const [saved, setSaved] = useState(false);

  // Hydrate the form once the profile loads.
  useEffect(() => {
    if (!profile) return;
    setFirstName(profile.first_name ?? '');
    setLastName(profile.last_name ?? '');
    setPhone(profile.phone ?? '');
    setPhoneCountry(countryFromE164(profile.phone) ?? 'ZA');
    setWhatsapp(profile.whatsapp_number ?? '');
    setHomeAddress(profile.home_address ?? '');
    if (profile.nationality && isNationalityCode(profile.nationality)) setNationality(profile.nationality);
  }, [profile]);

  // South Africans are asked for an SA ID number; everyone else for a passport number. Both optional.
  const isSa = nationality === 'ZA';
  const idTrimmed = idNumber.trim();
  const idValid = !idTrimmed || (isSa ? validateSaId(idTrimmed).valid : validatePassport(idTrimmed));

  const refresh = () => qc.invalidateQueries({ queryKey: ['me'] });

  /** A new account goes on to where it was heading, and the guided tour opens there. */
  const finishWelcome = () => {
    queueTour();
    router.push(next);
  };

  const save = useMutation({
    mutationFn: async () => {
      const mob = toE164(phone, phoneCountry);
      if (!mob) {
        throw new FieldError('phone', `Enter a valid ${COUNTRIES[phoneCountry].name} mobile number, e.g. ${COUNTRIES[phoneCountry].example}`);
      }
      if (!idValid) {
        throw new FieldError('idNumber', isSa ? 'Enter a valid 13-digit SA ID number, or leave it empty' : 'Enter a valid passport number, or leave it empty');
      }
      try {
        await api.me.updateProfile({
          first_name: firstName.trim(),
          last_name: lastName.trim(),
          full_name: `${firstName} ${lastName}`.trim(),
          phone: mob,
          whatsapp_number: whatsapp.trim() ? toE164(whatsapp) : null,
          home_address: homeAddress.trim() || null,
          nationality,
        });
      } catch (e) {
        if (e instanceof ApiError && e.status === 409) throw new FieldError('phone', e.message);
        throw e;
      }
      if (idTrimmed) {
        try {
          await api.me.submitIdentity({
            idType: isSa ? 'sa_id' : 'passport',
            idNumber: isSa ? idTrimmed.replace(/\D/g, '') : normalizeIdNumber(idTrimmed),
            idCountry: nationalityName(nationality),
          });
        } catch (e) {
          if (e instanceof ApiError && e.status === 409) throw new FieldError('idNumber', 'That number is already linked to another account.');
          throw e;
        }
      }
    },
    onSuccess: () => {
      setError(undefined);
      setFieldErrors({});
      setIdNumber('');
      refresh();
      if (welcome) return finishWelcome();
      setSaved(true);
      setTimeout(() => setSaved(false), 2000);
    },
    onError: (e: Error) => {
      if (e instanceof FieldError) {
        setFieldErrors({ [e.field]: e.message });
        setError(undefined);
      } else {
        setFieldErrors({});
        setError(e.message || 'Could not save');
      }
    },
  });

  const uploadAvatar = useMutation({
    mutationFn: async (file: File) => {
      const url = await uploadImage('avatars', file);
      await api.me.updateProfile({ avatar_url: url });
    },
    onSuccess: refresh,
    onError: (e: Error) => setError(e.message || 'Upload failed'),
  });

  const signOut = async () => {
    await createClient().auth.signOut();
    router.push('/');
    router.refresh();
  };

  if (me.isLoading) return <p className="text-text-muted">Loading…</p>;

  return (
    <div className="mx-auto max-w-xl space-y-8">
      {welcome ? (
        <div className="rounded-[20px] border border-primary-300 bg-primary-100 p-4 sm:p-5">
          <p className="font-medium text-primary-700">Your account is ready. Now add your details.</p>
          <p className="mt-1 text-sm text-primary-700/90">
            Pros use your mobile number to reach you about a booking. The rest is optional.
          </p>
        </div>
      ) : null}

      {/* Identity */}
      <div className="flex flex-col items-center gap-2">
        <label className="relative cursor-pointer">
          <Avatar name={profile?.full_name ?? null} size={88} />
          <input
            type="file"
            accept="image/*"
            className="absolute inset-0 cursor-pointer opacity-0"
            disabled={uploadAvatar.isPending}
            onChange={(e) => {
              const f = e.target.files?.[0];
              if (f) uploadAvatar.mutate(f);
              e.target.value = '';
            }}
          />
          <span className="absolute -bottom-1 -right-1 rounded-[20px] border border-primary-300 bg-primary-100 px-2 py-0.5 text-xs font-medium text-primary-700">
            {uploadAvatar.isPending ? '…' : 'Edit'}
          </span>
        </label>
        <h1 className="text-xl">{profile?.full_name ?? 'Your profile'}</h1>
        {profile?.client_rating != null ? (
          <Stars rating={profile.client_rating} count={profile.client_rating_count ?? undefined} />
        ) : null}
      </div>

      {/* Become / switch to provider. Hidden on a new account's first visit, to keep it to one job. */}
      {welcome ? null : (
        <Link href="/app/studio">
          <Card className="flex items-center justify-between border-primary-300 bg-primary-100 transition-colors hover:bg-primary-200">
            <div>
              <p className="font-medium text-primary-700">{isPractitioner ? 'Your studio' : 'Become a provider'}</p>
              <p className="text-sm text-text-muted">
                {isPractitioner ? 'Manage services, portfolio & availability.' : 'Offer your services on SMOMO.'}
              </p>
            </div>
            <Icon icon={faBriefcase} size={22} />
          </Card>
        </Link>
      )}

      {/* Edit details */}
      <Card className="space-y-3">
        <p className="font-medium">Your details</p>
        <div className="grid grid-cols-2 gap-3">
          <input placeholder="First name" className={inputCls} value={firstName} onChange={(e) => setFirstName(e.target.value)} />
          <input placeholder="Last name" className={inputCls} value={lastName} onChange={(e) => setLastName(e.target.value)} />
        </div>
        <Field label="Mobile number" error={fieldErrors.phone} hint="Pros use this to reach you about a booking.">
          <PhoneInput
            country={phoneCountry}
            onCountryChange={setPhoneCountry}
            value={phone}
            onChange={(v) => {
              setPhone(v);
              setFieldErrors((f) => ({ ...f, phone: undefined }));
            }}
            invalid={!!fieldErrors.phone}
          />
        </Field>
        <input placeholder="WhatsApp (optional), e.g. +266 5812 3456" aria-label="WhatsApp number" className={inputCls} value={whatsapp} onChange={(e) => setWhatsapp(e.target.value)} />

        <Field label="Nationality">
          <select
            className="input cursor-pointer"
            value={nationality}
            onChange={(e) => {
              setNationality(e.target.value);
              setFieldErrors((f) => ({ ...f, idNumber: undefined }));
            }}
          >
            {NATIONALITIES.map((n) => (
              <option key={n.code} value={n.code}>
                {n.name}
              </option>
            ))}
          </select>
        </Field>
        <Field
          label={isSa ? 'SA ID number (optional)' : 'Passport number (optional)'}
          error={fieldErrors.idNumber}
          hint={
            identity && !idTrimmed ? (
              `On file: ${identity.id_type === 'sa_id' ? 'SA ID' : 'passport'} ending in ${identity.id_last3}. Type a new number to replace it.`
            ) : idTrimmed && idValid ? (
              <span className="inline-flex items-center gap-1.5 text-success">
                <CheckIcon size={14} /> Looks right
              </span>
            ) : (
              'Never shown on your profile.'
            )
          }
        >
          <input
            className="input tnum"
            value={idNumber}
            onChange={(e) => {
              setIdNumber(e.target.value);
              setFieldErrors((f) => ({ ...f, idNumber: undefined }));
            }}
            inputMode={isSa ? 'numeric' : 'text'}
            maxLength={isSa ? 17 : 20}
            autoComplete="off"
            aria-invalid={!!fieldErrors.idNumber || undefined}
          />
        </Field>
        {profile ? (
          <AddressField
            key={profile.id}
            label="Home address (optional)"
            initialText={profile.home_address ?? ''}
            value={null}
            showMap={false}
            onText={setHomeAddress}
            onChange={(p) => p && setHomeAddress(p.label)}
          />
        ) : null}
        {error ? <p className="text-sm text-danger">{error}</p> : null}
        <button
          onClick={() => save.mutate()}
          disabled={save.isPending}
          className="btn btn-primary w-full"
        >
          {save.isPending ? (
            'Saving…'
          ) : saved ? (
            <span className="inline-flex items-center gap-1.5">
              <CheckIcon /> Saved
            </span>
          ) : welcome ? (
            'Save and continue'
          ) : (
            'Save changes'
          )}
        </button>
        {welcome ? (
          <button type="button" onClick={finishWelcome} className="btn btn-outline w-full">
            Skip for now
          </button>
        ) : null}
      </Card>

      {isAdmin ? (
        <Link href="/app/admin" className="block text-center font-medium text-primary-700">
          Admin dashboard →
        </Link>
      ) : null}

      <button
        onClick={signOut}
        className="btn btn-outline w-full"
      >
        Sign out
      </button>
    </div>
  );
}
