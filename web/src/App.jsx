import { BrowserRouter, Navigate, Route, Routes } from 'react-router-dom'
import { configured } from './lib/supabase'
import { AuthProvider } from './auth/AuthProvider'
import { Guard, Landing, Protected } from './auth/guards'
import SetupScreen from './components/SetupScreen'
import Shell from './components/Shell'
import Login from './pages/Login'
import LiveLeads from './pages/LiveLeads'
import Broadcast from './pages/Broadcast'
import AdminLayout from './pages/admin/AdminLayout'
import Users from './pages/admin/Users'
import Audit from './pages/admin/Audit'
import Uploads from './pages/admin/Uploads'

const ROUTER_FLAGS = { v7_startTransition: true, v7_relativeSplatPath: true }

export default function App() {
  if (!configured) return <SetupScreen />

  return (
    <BrowserRouter future={ROUTER_FLAGS}>
      <AuthProvider>
        <Routes>
          <Route path="/login" element={<Login />} />
          <Route element={<Protected />}>
            <Route element={<Shell />}>
              <Route index element={<Landing />} />
              <Route
                path="live"
                element={
                  <Guard tab="live">
                    <LiveLeads />
                  </Guard>
                }
              />
              <Route
                path="broadcast"
                element={
                  <Guard tab="broadcast">
                    <Broadcast />
                  </Guard>
                }
              />
              <Route
                path="admin"
                element={
                  <Guard tab="admin">
                    <AdminLayout />
                  </Guard>
                }
              >
                <Route index element={<Navigate to="/admin/users" replace />} />
                <Route path="users" element={<Users />} />
                <Route path="audit" element={<Audit />} />
                <Route path="uploads" element={<Uploads />} />
                <Route path="*" element={<Navigate to="/admin/users" replace />} />
              </Route>
              <Route path="*" element={<Landing />} />
            </Route>
          </Route>
        </Routes>
      </AuthProvider>
    </BrowserRouter>
  )
}
