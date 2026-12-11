import { useMemo } from 'react'
import { useAuth } from './AuthProvider'

// Single source of truth for which areas exist and who may open them.
// The nav, the route guards and the landing redirect all read this list.
const TABS = [
  { id: 'live', to: '/live', label: 'Live Leads', icon: 'bolt', allowed: (auth) => auth.can('live_leads') },
  {
    id: 'broadcast',
    to: '/broadcast',
    label: 'Broadcast',
    icon: 'megaphone',
    allowed: (auth) => auth.can('broadcast'),
  },
  { id: 'admin', to: '/admin', label: 'Admin', icon: 'shield', allowed: (auth) => auth.isAdmin },
]

export function useAllowedTabs() {
  const auth = useAuth()
  return useMemo(() => TABS.filter((tab) => tab.allowed(auth)), [auth])
}
