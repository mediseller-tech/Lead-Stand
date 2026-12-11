export default function SetupScreen() {
  return (
    <div className="center">
      <section className="card auth setup">
        <img className="logo-img big" src="/logo.jpg" alt="Mediseller" />
        <h1>Lead-Stand setup required</h1>
        <p className="muted">
          This build has no Supabase connection configured. Add these two variables, then restart the dev server or
          rebuild:
        </p>
        <ul className="setup-list">
          <li>
            <code>VITE_SUPABASE_URL</code> - your project URL
          </li>
          <li>
            <code>VITE_SUPABASE_PUBLISHABLE_KEY</code> - your project's publishable key
          </li>
        </ul>
        <p className="muted">
          Locally, copy <code>.env.example</code> to <code>.env</code>. On Cloudflare, add them as build variables. Never
          use the database password or the secret key here.
        </p>
      </section>
    </div>
  )
}
