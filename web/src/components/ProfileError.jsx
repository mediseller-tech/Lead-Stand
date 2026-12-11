import { useState } from 'react'
import { useAuth } from '../auth/AuthProvider'
import ErrorMessage from './ErrorMessage'

export default function ProfileError() {
  const { profileError, refreshProfile, signOut } = useAuth()
  const [retrying, setRetrying] = useState(false)

  async function retry() {
    setRetrying(true)
    await refreshProfile()
    setRetrying(false)
  }

  return (
    <div className="center">
      <section className="card auth">
        <img className="logo-img big" src="/logo.jpg" alt="Mediseller" />
        <h1>We could not load your account</h1>
        <ErrorMessage>{profileError}</ErrorMessage>
        <button type="button" className="btn ghost" onClick={retry} disabled={retrying}>
          {retrying ? 'Retrying…' : 'Try again'}
        </button>
        <button type="button" className="btn primary" onClick={signOut}>
          Sign out
        </button>
      </section>
    </div>
  )
}
