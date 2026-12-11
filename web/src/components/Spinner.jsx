export default function Spinner({ page = false }) {
  return (
    <div className={page ? 'center' : 'center-sm'} role="status">
      <div className="spinner" />
      <span className="sr-only">Loading…</span>
    </div>
  )
}
