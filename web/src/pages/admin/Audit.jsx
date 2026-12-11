import { fetchAuditLog } from '../../lib/api'
import { AUDIT_PAGE_SIZE } from '../../lib/constants'
import { formatTime, shortId } from '../../lib/format'
import { useAsync } from '../../lib/useAsync'
import ErrorMessage from '../../components/ErrorMessage'
import Icon from '../../components/Icon'
import Spinner from '../../components/Spinner'

function Detail({ value }) {
  if (!value || Object.keys(value).length === 0) return <span className="muted">–</span>
  return (
    <details>
      <summary>View</summary>
      <pre>{JSON.stringify(value, null, 2)}</pre>
    </details>
  )
}

export default function Audit() {
  const { data: rows, loading, error, reload } = useAsync(fetchAuditLog)

  return (
    <>
      <div className="page-head">
        <h1 className="page-title">Audit log</h1>
        <button type="button" className="btn ghost sm" onClick={reload} disabled={loading}>
          <Icon name="refresh" size={16} /> Refresh
        </button>
      </div>
      <p className="muted">Latest {AUDIT_PAGE_SIZE} entries, newest first. The log is append-only.</p>

      {error && <ErrorMessage>{error}</ErrorMessage>}
      {loading && !rows && <Spinner />}
      {rows && rows.length === 0 && <p className="empty">No audit entries yet.</p>}
      {rows && rows.length > 0 && (
        <div className="table-wrap">
          <table>
            <thead>
              <tr>
                <th scope="col">Time</th>
                <th scope="col">Actor</th>
                <th scope="col">Action</th>
                <th scope="col">Entity</th>
                <th scope="col">Detail</th>
              </tr>
            </thead>
            <tbody>
              {rows.map((row) => (
                <tr key={row.id}>
                  <td className="nowrap">{formatTime(row.occurred_at)}</td>
                  <td>
                    {row.actor_id ? (
                      <code title={row.actor_id}>{shortId(row.actor_id)}</code>
                    ) : (
                      <span className="muted">system</span>
                    )}
                  </td>
                  <td>{row.action}</td>
                  <td>
                    {row.entity ?? <span className="muted">–</span>}
                    {row.entity_id && (
                      <code className="entity-id" title={row.entity_id}>
                        {shortId(row.entity_id)}
                      </code>
                    )}
                  </td>
                  <td>
                    <Detail value={row.detail} />
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </>
  )
}
