import { NavLink, Outlet } from 'react-router-dom'
import { useAuth } from '../auth/AuthProvider'
import { useAllowedTabs } from '../auth/tabs'
import Icon from './Icon'

export default function Shell() {
  const { user, isAdmin, signOut } = useAuth()
  const tabs = useAllowedTabs()

  return (
    <div className="shell">
      <header className="topbar">
        <div className="brand">
          <img className="logo-img" src="/logo.jpg" alt="" />
          <span>Lead-Stand</span>
        </div>
        <div className="who">
          <span className="who-email" title={user.email}>
            {user.email}
          </span>
          <span className={isAdmin ? 'badge admin' : 'badge'}>{isAdmin ? 'Admin' : 'Sales'}</span>
          <button type="button" className="icon-btn" onClick={signOut} aria-label="Sign out">
            <Icon name="logout" />
          </button>
        </div>
      </header>

      {tabs.length > 0 && (
        <nav className="nav" aria-label="Main">
          {tabs.map((tab) => (
            <NavLink key={tab.id} to={tab.to}>
              <Icon name={tab.icon} size={22} />
              <span>{tab.label}</span>
            </NavLink>
          ))}
        </nav>
      )}

      <main className="content">
        <Outlet />
      </main>
    </div>
  )
}
