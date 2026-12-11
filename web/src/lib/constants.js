// Mirrors the CHECK constraints and defaults of public.profiles (supabase/migrations).
export const PROFILE_COLUMNS =
  'id, email, full_name, role, is_active, modules, lead_types, reveal_quota_per_hour, search_quota_per_hour, created_at'

export const ROLES = [
  { id: 'admin', label: 'Admin' },
  { id: 'sales', label: 'Sales' },
]

export const MODULES = [
  { id: 'live_leads', label: 'Live Leads' },
  { id: 'broadcast', label: 'Broadcast' },
]
export const MODULE_IDS = MODULES.map((m) => m.id)

export const LEAD_TYPE_IDS = ['Domestic', 'International']

export const REVEAL_QUOTA_MAX = 1000
export const SEARCH_QUOTA_MAX = 5000

export const AUDIT_PAGE_SIZE = 100
