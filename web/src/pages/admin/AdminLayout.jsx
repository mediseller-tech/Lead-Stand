import { NavLink, Outlet } from 'react-router-dom'

export default function AdminLayout() {
  return (
    <>
      <nav className="subnav" aria-label="Admin sections">
        <NavLink to="/admin/users">Users</NavLink>
        <NavLink to="/admin/audit">Audit log</NavLink>
        <NavLink to="/admin/uploads">Uploads</NavLink>
      </nav>
      <Outlet />
    </>
  )
}
