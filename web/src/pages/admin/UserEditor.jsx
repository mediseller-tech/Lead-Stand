import { useEffect, useRef, useState } from 'react'
import { setUserAccess } from '../../lib/api'
import { LEAD_TYPE_IDS, MODULES, REVEAL_QUOTA_MAX, ROLES, SEARCH_QUOTA_MAX } from '../../lib/constants'
import ErrorMessage from '../../components/ErrorMessage'
import Icon from '../../components/Icon'

const toggle = (list, value) => (list.includes(value) ? list.filter((v) => v !== value) : [...list, value])

// Whole number within [0, max], or null when the input is not valid.
function parseQuota(text, max) {
  const n = Number(text)
  return text.trim() !== '' && Number.isInteger(n) && n >= 0 && n <= max ? n : null
}

function CheckGroup({ legend, options, selected, onToggle }) {
  return (
    <fieldset className="group">
      <legend>{legend}</legend>
      {options.map((option) => (
        <label className="check" key={option.id}>
          <input type="checkbox" checked={selected.includes(option.id)} onChange={() => onToggle(option.id)} />
          <span>{option.label}</span>
        </label>
      ))}
    </fieldset>
  )
}

const LEAD_TYPE_OPTIONS = LEAD_TYPE_IDS.map((id) => ({ id, label: id }))

export default function UserEditor({ user, isSelf, onClose, onSaved }) {
  const dialogRef = useRef(null)
  const [role, setRole] = useState(user.role)
  const [isActive, setIsActive] = useState(user.is_active)
  const [modules, setModules] = useState(user.modules)
  const [leadTypes, setLeadTypes] = useState(user.lead_types)
  const [revealQuota, setRevealQuota] = useState(String(user.reveal_quota_per_hour))
  const [searchQuota, setSearchQuota] = useState(String(user.search_quota_per_hour))
  const [error, setError] = useState(null)
  const [busy, setBusy] = useState(false)

  useEffect(() => {
    const dialog = dialogRef.current
    if (!dialog.open) dialog.showModal()
  }, [])

  async function submit(event) {
    event.preventDefault()
    const reveal = parseQuota(revealQuota, REVEAL_QUOTA_MAX)
    const search = parseQuota(searchQuota, SEARCH_QUOTA_MAX)
    if (reveal === null || search === null) {
      setError(`Quotas must be whole numbers: reveal 0 to ${REVEAL_QUOTA_MAX}, search 0 to ${SEARCH_QUOTA_MAX}.`)
      return
    }
    setBusy(true)
    setError(null)
    try {
      await setUserAccess(user.id, { role, isActive, modules, leadTypes, revealQuota: reveal, searchQuota: search })
      onSaved()
    } catch (err) {
      setError(err.message)
      setBusy(false)
    }
  }

  return (
    <dialog
      ref={dialogRef}
      className="sheet"
      aria-labelledby="editor-title"
      onClose={onClose}
      onClick={(event) => event.target === event.currentTarget && onClose()}
    >
      <form className="sheet-body" onSubmit={submit}>
        <div className="sheet-head">
          <div>
            <h2 id="editor-title">Edit access</h2>
            <p className="muted break">{user.email ?? user.id}</p>
          </div>
          <button type="button" className="icon-btn" onClick={onClose} aria-label="Close">
            <Icon name="close" />
          </button>
        </div>

        <label className="field">
          <span>Role</span>
          <select value={role} onChange={(e) => setRole(e.target.value)} disabled={isSelf}>
            {ROLES.map((r) => (
              <option key={r.id} value={r.id}>
                {r.label}
              </option>
            ))}
          </select>
        </label>

        <label className="check">
          <input type="checkbox" checked={isActive} onChange={(e) => setIsActive(e.target.checked)} disabled={isSelf} />
          <span>Active (can sign in and use the app)</span>
        </label>
        {isSelf && <p className="muted small">You cannot change your own role or deactivate yourself.</p>}

        <CheckGroup
          legend="Modules"
          options={MODULES}
          selected={modules}
          onToggle={(id) => setModules(toggle(modules, id))}
        />
        <CheckGroup
          legend="Lead types"
          options={LEAD_TYPE_OPTIONS}
          selected={leadTypes}
          onToggle={(id) => setLeadTypes(toggle(leadTypes, id))}
        />
        {role === 'admin' && (
          <p className="muted small">Admins can use every module and see every lead type, whatever is ticked above.</p>
        )}

        <div className="field-row">
          <label className="field">
            <span>Reveal quota per hour</span>
            <input
              type="number"
              inputMode="numeric"
              min="0"
              max={REVEAL_QUOTA_MAX}
              step="1"
              value={revealQuota}
              onChange={(e) => setRevealQuota(e.target.value)}
              required
            />
          </label>
          <label className="field">
            <span>Search quota per hour</span>
            <input
              type="number"
              inputMode="numeric"
              min="0"
              max={SEARCH_QUOTA_MAX}
              step="1"
              value={searchQuota}
              onChange={(e) => setSearchQuota(e.target.value)}
              required
            />
          </label>
        </div>

        {error && <ErrorMessage>{error}</ErrorMessage>}

        <div className="row-btns">
          <button type="button" className="btn ghost" onClick={onClose}>
            Cancel
          </button>
          <button type="submit" className="btn primary" disabled={busy}>
            {busy ? 'Saving…' : 'Save'}
          </button>
        </div>
      </form>
    </dialog>
  )
}
