import { useEffect, useState } from 'react'
import { getBikes, type Bike } from '../../services/bikes-api'

/** Loads the rider's bikes (retired included) and their last-used bike once. */
export function useBikes(): { bikes: Bike[]; lastUsedBikeId: number | null; loaded: boolean } {
  const [state, setState] = useState<{ bikes: Bike[]; lastUsedBikeId: number | null; loaded: boolean }>({
    bikes: [],
    lastUsedBikeId: null,
    loaded: false,
  })

  useEffect(() => {
    let cancelled = false
    void (async () => {
      try {
        const result = await getBikes(true)
        if (!cancelled) {
          setState({
            bikes: result.ok && result.data ? result.data.bikes : [],
            lastUsedBikeId: result.ok && result.data ? (result.data.lastUsedBikeId ?? null) : null,
            loaded: true,
          })
        }
      } catch {
        if (!cancelled) setState((current) => ({ ...current, loaded: true })) // bikes are optional
      }
    })()
    return () => {
      cancelled = true
    }
  }, [])

  return state
}
