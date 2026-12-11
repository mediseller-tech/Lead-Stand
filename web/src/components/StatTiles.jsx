import { formatCount } from '../lib/format'

// tiles: [{ label, value }]; a null value renders a dash while loading or after an error.
export default function StatTiles({ tiles, busy }) {
  return (
    <div className="stats" aria-busy={busy}>
      {tiles.map((tile) => (
        <div className="card stat" key={tile.label}>
          <span className="stat-label">{tile.label}</span>
          <strong className="stat-value">{formatCount(tile.value)}</strong>
        </div>
      ))}
    </div>
  )
}
