import PhaseCard from '../../components/PhaseCard'

export default function Uploads() {
  return (
    <>
      <h1 className="page-title">Uploads</h1>
      <PhaseCard phase={3} title="Upload & column picker arrives in Phase 3">
        <p className="muted">
          Admins will upload CSV or Excel files here, choose which columns to keep and mark sensitive columns.
        </p>
      </PhaseCard>
    </>
  )
}
