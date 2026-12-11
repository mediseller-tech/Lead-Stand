import { useAuth } from '../auth/AuthProvider'
import { countRows } from '../lib/api'
import { useAsync } from '../lib/useAsync'
import ErrorMessage from '../components/ErrorMessage'
import PhaseCard from '../components/PhaseCard'
import StatTiles from '../components/StatTiles'

export default function LiveLeads() {
  const { leadTypes } = useAuth()

  // Real query through RLS: counts only cover the lead types this user may see.
  const { data, loading, error } = useAsync(
    () =>
      Promise.all([
        countRows('live_leads'),
        ...leadTypes.map((type) => countRows('live_leads', (query) => query.eq('lead_type', type))),
      ]),
    [leadTypes.join(',')],
  )

  const labels = ['All leads', ...leadTypes]
  const tiles = labels.map((label, i) => ({ label, value: data?.[i] ?? null }))

  return (
    <>
      <h1 className="page-title">Live Leads</h1>
      {error && <ErrorMessage>{error}</ErrorMessage>}
      <StatTiles tiles={tiles} busy={loading} />
      <PhaseCard phase={2} title="Live feed, search and call/WhatsApp actions arrive in Phase 2">
        <p className="muted">
          The counts above are read live from the database under your own access rules, so they only include the lead
          types you are allowed to see.
        </p>
      </PhaseCard>
    </>
  )
}
