import { useEffect, useState } from 'react'
import { Link, useParams } from 'react-router-dom'
import { getBike, getBikePictureUrl, type Bike } from '../../services/bikes-api'
import './BikePage.css'

function formatMiles(miles: number): string {
  return miles.toLocaleString('en-US', { maximumFractionDigits: 1 })
}

export function BikePage() {
  const { bikeId } = useParams()
  const [bike, setBike] = useState<Bike | null>(null)
  const [error, setError] = useState('')

  useEffect(() => {
    void (async () => {
      const result = await getBike(Number(bikeId))
      if (result.ok && result.data) {
        setBike(result.data)
      } else {
        setError(result.error?.message ?? 'Bike was not found.')
      }
    })()
  }, [bikeId])

  if (error) {
    return (
      <main className="bike-page">
        <p role="alert">{error}</p>
        <Link to="/bikes">← All bikes</Link>
      </main>
    )
  }

  if (!bike) {
    return <main className="bike-page"><p>Loading…</p></main>
  }

  return (
    <main className="bike-page">
      <p><Link to="/bikes">← All bikes</Link></p>
      <section className="bike-hero">
        <div className="bike-hero-picture">
          {bike.hasPicture ? (
            <img src={getBikePictureUrl(bike.bikeId, bike.version)} alt={`${bike.name} picture`} />
          ) : (
            <span data-testid="bike-picture-placeholder" aria-hidden="true">🚲</span>
          )}
        </div>
        <div className="bike-hero-copy">
          <p className="bike-hero-code">{bike.bikeCode}</p>
          <h1>{bike.name}</h1>
          {bike.isRetired ? <span className="bike-hero-badge">Retired</span> : null}
          {bike.serialNumber ? <p className="bike-hero-serial">Serial <span>{bike.serialNumber}</span></p> : null}
        </div>
        <div className="bike-hero-total">
          <p className="bike-hero-total-label">Total miles</p>
          <p className="bike-hero-total-value">{formatMiles(bike.totalMiles)}</p>
        </div>
      </section>

      <section className="bike-stats">
        <article><h2>Ride miles</h2><p>{formatMiles(bike.rideMiles)}</p></article>
        <article><h2>Starting miles</h2><p>{formatMiles(bike.startingMiles)}</p></article>
        <article><h2>Rides</h2><p>{bike.rideCount}</p></article>
      </section>
    </main>
  )
}
