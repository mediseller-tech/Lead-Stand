import { countRows } from '../lib/api'
import { useAsync } from '../lib/useAsync'
import ErrorMessage from '../components/ErrorMessage'
import PhaseCard from '../components/PhaseCard'
import StatTiles from '../components/StatTiles'

export default function Broadcast() {
  const { data, loading, error } = useAsync(() => Promise.all([countRows('broadcast_records'), countRows('uploads')]))

  const tiles = [
    { label: 'Broadcast records', value: data?.[0] ?? null },
    { label: 'Uploads', value: data?.[1] ?? null },
  ]

  return (
    <>
      <h1 className="page-title">Broadcast</h1>
      {error && <ErrorMessage>{error}</ErrorMessage>}
      <StatTiles tiles={tiles} busy={loading} />
      <PhaseCard phase={3} title="Broadcast list search and selection arrive in Phase 3">
        <p className="muted">The counts above are read live from the database under your own access rules.</p>
      </PhaseCard>
    </>
  )
}
