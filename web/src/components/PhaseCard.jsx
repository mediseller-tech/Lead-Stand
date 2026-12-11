export default function PhaseCard({ phase, title, children }) {
  return (
    <section className="card phase">
      <span className="phase-pill">Phase {phase}</span>
      <h2>{title}</h2>
      {children}
    </section>
  )
}
