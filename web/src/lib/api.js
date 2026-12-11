import { supabase } from './supabase'
import { AUDIT_PAGE_SIZE, PROFILE_COLUMNS } from './constants'

function unwrap({ data, error }) {
  if (error) throw new Error(error.message)
  return data
}

// Head-only row count (no rows are transferred). RLS decides what the caller may count.
export async function countRows(table, narrow = (query) => query) {
  const { count, error } = await narrow(supabase.from(table).select('id', { count: 'exact', head: true }))
  if (error) throw new Error(error.message)
  return count ?? 0
}

export async function fetchProfiles() {
  return unwrap(await supabase.from('profiles').select(PROFILE_COLUMNS).order('created_at', { ascending: false }))
}

// Server-side authority: only an active admin may call this, and it refuses self-demotion.
export async function setUserAccess(userId, access) {
  return unwrap(
    await supabase.rpc('admin_set_user_access', {
      p_user_id: userId,
      p_role: access.role,
      p_is_active: access.isActive,
      p_modules: access.modules,
      p_lead_types: access.leadTypes,
      p_reveal_quota_per_hour: access.revealQuota,
      p_search_quota_per_hour: access.searchQuota,
    }),
  )
}

export async function fetchAuditLog() {
  return unwrap(
    await supabase
      .from('audit_log')
      .select('id, occurred_at, actor_id, action, entity, entity_id, detail')
      .order('occurred_at', { ascending: false })
      .order('id', { ascending: false })
      .limit(AUDIT_PAGE_SIZE),
  )
}
