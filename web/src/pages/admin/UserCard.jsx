import { MODULES } from '../../lib/constants'
import { formatDate } from '../../lib/format'

const moduleLabel = (id) => MODULES.find((m) => m.id === id)?.label ?? id

function Chips({ items, all }) {
  if (all) return <span className="chip on">All</span>
  if (items.length === 0) return <span className="muted">None</span>
  return items.map((item) => (
    <span className="chip" key={item}>
      {item}
    </span>
  ))
}

export default function UserCard({ user, isSelf, busy, onEdit, onApprove }) {
  const isAdmin = user.role === 'admin'

  return (
    <article className={user.is_active ? 'card user' : 'card user waiting'}>
      <header className="user-head">
        <div className="user-id">
          <strong className="break">{user.full_name || user.email || user.id}</strong>
          {user.full_name && <span className="muted break">{user.email}</span>}
        </div>
        <div className="badges">
          <span className={isAdmin ? 'badge admin' : 'badge'}>{isAdmin ? 'Admin' : 'Sales'}</span>
          <span className={user.is_active ? 'badge ok' : 'badge warn'}>{user.is_active ? 'Active' : 'Inactive'}</span>
          {isSelf && <span className="badge">You</span>}
        </div>
      </header>

      <dl className="facts">
        <div>
          <dt>Modules</dt>
          <dd className="chips">
            <Chips items={user.modules.map(moduleLabel)} all={isAdmin} />
          </dd>
        </div>
        <div>
          <dt>Lead types</dt>
          <dd className="chips">
            <Chips items={user.lead_types} all={isAdmin} />
          </dd>
        </div>
        <div>
          <dt>Quotas per hour</dt>
          <dd>
            Reveal {user.reveal_quota_per_hour} · Search {user.search_quota_per_hour}
          </dd>
        </div>
        <div>
          <dt>Joined</dt>
          <dd>{formatDate(user.created_at)}</dd>
        </div>
      </dl>

      <div className="user-actions">
        {!user.is_active && (
          <button type="button" className="btn primary sm" onClick={onApprove} disabled={busy}>
            {busy ? 'Approving…' : 'Approve'}
          </button>
        )}
        <button type="button" className="btn ghost sm" onClick={onEdit} disabled={busy}>
          Edit
        </button>
      </div>
    </article>
  )
}
