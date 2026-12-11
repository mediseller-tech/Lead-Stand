import { useState } from 'react'
import { useAuth } from '../../auth/AuthProvider'
import { fetchProfiles, setUserAccess } from '../../lib/api'
import { LEAD_TYPE_IDS, MODULE_IDS } from '../../lib/constants'
import { useAsync } from '../../lib/useAsync'
import ErrorMessage from '../../components/ErrorMessage'
import Icon from '../../components/Icon'
import Spinner from '../../components/Spinner'
import UserCard from './UserCard'
import UserEditor from './UserEditor'

export default function Users() {
  const { user: me } = useAuth()
  const { data, loading, error, reload } = useAsync(fetchProfiles)
  const [editingId, setEditingId] = useState(null)
  const [approvingId, setApprovingId] = useState(null)
  const [notice, setNotice] = useState(null)

  const users = data ?? []
  const waiting = users.filter((u) => !u.is_active)
  const active = users.filter((u) => u.is_active)
  const editing = users.find((u) => u.id === editingId) ?? null

  // Quick approve: least privilege (sales) with every module and lead type; quotas stay as they are.
  async function approve(user) {
    setApprovingId(user.id)
    setNotice(null)
    try {
      await setUserAccess(user.id, {
        role: 'sales',
        isActive: true,
        modules: MODULE_IDS,
        leadTypes: LEAD_TYPE_IDS,
        revealQuota: user.reveal_quota_per_hour,
        searchQuota: user.search_quota_per_hour,
      })
      reload()
    } catch (err) {
      setNotice(`Could not approve ${user.email ?? user.id}: ${err.message}`)
    } finally {
      setApprovingId(null)
    }
  }

  const renderCard = (user) => (
    <li key={user.id}>
      <UserCard
        user={user}
        isSelf={user.id === me.id}
        busy={approvingId === user.id}
        onEdit={() => setEditingId(user.id)}
        onApprove={() => approve(user)}
      />
    </li>
  )

  return (
    <>
      <div className="page-head">
        <h1 className="page-title">Users</h1>
        <button type="button" className="btn ghost sm" onClick={reload} disabled={loading}>
          <Icon name="refresh" size={16} /> Refresh
        </button>
      </div>

      {error && <ErrorMessage>{error}</ErrorMessage>}
      {notice && <ErrorMessage>{notice}</ErrorMessage>}
      {loading && !data && <Spinner />}

      {waiting.length > 0 && (
        <section aria-labelledby="waiting-title">
          <h2 id="waiting-title" className="section-title">
            Awaiting approval <span className="count-pill">{waiting.length}</span>
          </h2>
          <p className="muted small">
            Inactive accounts cannot use the app. Approve activates the user as Sales with both modules and lead types.
          </p>
          <ul className="user-list">{waiting.map(renderCard)}</ul>
        </section>
      )}

      {data && (
        <section aria-labelledby="active-title">
          <h2 id="active-title" className="section-title">
            Active users <span className="count-pill">{active.length}</span>
          </h2>
          {active.length === 0 ? (
            <p className="empty">No active users.</p>
          ) : (
            <ul className="user-list">{active.map(renderCard)}</ul>
          )}
        </section>
      )}

      {editing && (
        <UserEditor
          key={editing.id}
          user={editing}
          isSelf={editing.id === me.id}
          onClose={() => setEditingId(null)}
          onSaved={() => {
            setEditingId(null)
            reload()
          }}
        />
      )}
    </>
  )
}
