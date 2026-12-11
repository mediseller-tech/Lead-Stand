import { createClient } from '@supabase/supabase-js'

const url = (import.meta.env.VITE_SUPABASE_URL ?? '').trim()
// VITE_SUPABASE_ANON_KEY is accepted as a fallback for projects that still use the legacy key name.
const key = (import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY || import.meta.env.VITE_SUPABASE_ANON_KEY || '').trim()

const isPlaceholder = (value) => /YOUR-/i.test(value)
const isHttpUrl = (value) => /^https?:\/\/[^\s/]+/i.test(value)

export const configured = isHttpUrl(url) && key !== '' && !isPlaceholder(url) && !isPlaceholder(key)

export const supabase = configured
  ? createClient(url, key, { auth: { persistSession: true, autoRefreshToken: true } })
  : null
