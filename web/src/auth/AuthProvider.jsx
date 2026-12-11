import { createContext, useCallback, useContext, useEffect, useMemo, useState } from 'react'
import { supabase } from '../lib/supabase'
import { LEAD_TYPE_IDS, PROFILE_COLUMNS } from '../lib/constants'

const AuthContext = createContext(null)

// The profile result is stored with the user it belongs to, so a stale row from a previous
// user can never be mistaken for the current user's profile.
const NO_PROFILE = { userId: null, profile: null, error: null }

async function fetchOwnProfile(userId) {
  const { data, error } = await supabase
    .from('profiles')
    .select(PROFILE_COLUMNS)
    .eq('id', userId)
    .maybeSingle()
  return { userId, profile: data ?? null, error: error ? error.message : null }
}

const signOut = () => supabase.auth.signOut()

export function AuthProvider({ children }) {
  const [session, setSession] = useState(undefined) // undefined = not known yet, null = signed out
  const [own, setOwn] = useState(NO_PROFILE)

  useEffect(() => {
    let active = true
    supabase.auth.getSession().then(({ data }) => {
      if (active) setSession((current) => (current === undefined ? data.session : current))
    })
    // Only update state here: calling supabase APIs inside this callback can deadlock the client.
    const { data } = supabase.auth.onAuthStateChange((_event, next) => setSession(next))
    return () => {
      active = false
      data.subscription.unsubscribe()
    }
  }, [])

  const userId = session?.user?.id ?? null

  useEffect(() => {
    if (!userId) {
      setOwn(NO_PROFILE)
      return undefined
    }
    let active = true
    fetchOwnProfile(userId).then((next) => active && setOwn(next))
    return () => {
      active = false
    }
  }, [userId])

  const refreshProfile = useCallback(async () => {
    if (userId) setOwn(await fetchOwnProfile(userId))
  }, [userId])

  const value = useMemo(() => {
    const user = session?.user ?? null
    const mine = own.userId === userId
    const profile = mine ? own.profile : null

    let status = 'active'
    if (session === undefined || (userId && !mine)) status = 'loading'
    else if (!userId) status = 'signed_out'
    else if (own.error) status = 'error'
    else if (!profile?.is_active) status = 'pending'

    const isActive = status === 'active'
    const isAdmin = isActive && profile.role === 'admin'
    return {
      user,
      profile,
      status,
      profileError: mine ? own.error : null,
      isAdmin,
      can: (module) => isAdmin || (isActive && profile.modules.includes(module)),
      leadTypes: isAdmin ? LEAD_TYPE_IDS : isActive ? profile.lead_types : [],
      refreshProfile,
      signOut,
    }
  }, [session, userId, own, refreshProfile])

  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>
}

export function useAuth() {
  const value = useContext(AuthContext)
  if (!value) throw new Error('useAuth must be used inside <AuthProvider>')
  return value
}
