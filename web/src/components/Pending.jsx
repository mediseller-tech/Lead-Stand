import { useState } from 'react'
import { useAuth } from '../auth/AuthProvider'

export default function Pending() {
  const { user, refreshProfile, signOut } = useAuth()
  const [checking, setChecking] = useState(false)

  async function check() {
    setChecking(true)
    await refreshProfile()
    setChecking(false)
  }

  return (
    <div className="center">
      <section className="card auth">
        <img className="logo-img big" src="/logo.jpg" alt="Mediseller" />
        <h1>Your account is awaiting administrator approval</h1>
        <p className="muted">
          Signed in as <strong className="break">{user.email}</strong>. You will get access as soon as an
          administrator approves your account.
        </p>
        <button type="button" className="btn ghost" onClick={check} disabled={checking}>
          {checking ? 'Checking…' : 'Check again'}
        </button>
        <button type="button" className="btn primary" onClick={signOut}>
          Sign out
        </button>
      </section>
    </div>
  )
}
