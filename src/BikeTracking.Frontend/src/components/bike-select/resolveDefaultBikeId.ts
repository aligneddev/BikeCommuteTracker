import type { Bike } from '../../services/bikes-api'

/**
 * Default bike for a new ride: the chosen preset's bike, else the rider's last-used bike,
 * else none. Retired or unknown bikes are never defaulted.
 */
export function resolveDefaultBikeId(
  bikes: Bike[],
  presetBikeId: number | null | undefined,
  lastUsedBikeId: number | null | undefined
): number | null {
  const isActive = (bikeId: number | null | undefined): bikeId is number =>
    bikeId != null && bikes.some((bike) => bike.bikeId === bikeId && !bike.isRetired)

  if (isActive(presetBikeId)) return presetBikeId
  if (isActive(lastUsedBikeId)) return lastUsedBikeId
  return null
}
