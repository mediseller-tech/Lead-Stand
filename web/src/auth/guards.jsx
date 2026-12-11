import { Navigate, Outlet, useLocation } from 'react-router-dom'
import { useAuth } from './AuthProvider'
import { useAllowedTabs } from './tabs'
import NoAccess from '../components/NoAccess'
import Pending from '../components/Pending'
import ProfileError from '../components/ProfileError'
import Spinner from '../components/Spinner'

// Wraps every signed-in route: sends visitors to /login and shows the pending / error screens
// on ANY url until the account is active.
export function Protected() {
  const { status } = useAuth()
  const location = useLocation()

  if (status === 'loading') return <Spinner page />
  if (status === 'signed_out') return <Navigate to="/login" replace state={{ from: location }} />
  if (status === 'error') return <ProfileError />
  if (status === 'pending') return <Pending />
  return <Outlet />
}

// Blocks direct URL access to an area the user is not allowed to open.
export function Guard({ tab, children }) {
  const tabs = useAllowedTabs()
  if (tabs.some((t) => t.id === tab)) return children
  return <Landing />
}

// First allowed area, or a friendly "No access" when there is none.
export function Landing() {
  const tabs = useAllowedTabs()
  return tabs.length ? <Navigate to={tabs[0].to} replace /> : <NoAccess />
}
