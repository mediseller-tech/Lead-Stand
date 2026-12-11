import { useCallback, useEffect, useState } from 'react'

// Runs `load` on mount and whenever `deps` change; `reload()` runs it again.
// Previous data stays visible while a reload is in flight.
export function useAsync(load, deps = []) {
  const [state, setState] = useState({ data: null, error: null, loading: true })
  const [tick, setTick] = useState(0)

  useEffect(() => {
    let active = true
    setState((s) => ({ ...s, error: null, loading: true }))
    load().then(
      (data) => active && setState({ data, error: null, loading: false }),
      (err) => active && setState((s) => ({ ...s, error: err.message || String(err), loading: false })),
    )
    return () => {
      active = false
    }
    // `load` is intentionally not a dependency: callers pass the inputs it closes over as `deps`.
  }, [...deps, tick])

  const reload = useCallback(() => setTick((t) => t + 1), [])
  return { ...state, reload }
}
