import { useEffect, useState } from 'react'
import { Link } from 'react-router-dom'
import {
  createBike,
  deleteBike,
  getBikePictureUrl,
  getBikes,
  updateBike,
  uploadBikePicture,
  type Bike,
  type UpsertBikeRequest,
} from '../../services/bikes-api'
import { getRideHistory } from '../../services/ridesService'
import { ImageRejectedError, shrinkImage } from '../../utils/shrinkImage'
import './BikesPage.css'

const BIKE_CODE_PATTERN = /^[A-Z]{4}$/

interface BikeForm {
  name: string
  bikeCode: string
  serialNumber: string
  startingMiles: string
}

const EMPTY_FORM: BikeForm = { name: '', bikeCode: '', serialNumber: '', startingMiles: '0' }

function formatMiles(miles: number): string {
  return miles.toLocaleString('en-US', { maximumFractionDigits: 1 })
}

export function BikesPage() {
  const [bikes, setBikes] = useState<Bike[]>([])
  const [loaded, setLoaded] = useState(false)
  const [editingId, setEditingId] = useState<number | null>(null)
  const [form, setForm] = useState<BikeForm>(EMPTY_FORM)
  const [pictureFile, setPictureFile] = useState<File | null>(null)
  const [pendingRideCount, setPendingRideCount] = useState<number | null>(null)
  const [error, setError] = useState('')
  const [success, setSuccess] = useState('')

  useEffect(() => {
    void (async () => {
      const result = await getBikes(true)
      if (result.ok && result.data) {
        setBikes(result.data.bikes)
      } else {
        setError(result.error?.message ?? 'Failed to load bikes.')
      }
      setLoaded(true)
    })()
  }, [])

  function resetForm(): void {
    setEditingId(null)
    setForm(EMPTY_FORM)
    setPictureFile(null)
    setPendingRideCount(null)
  }

  function startEdit(bike: Bike): void {
    setEditingId(bike.bikeId)
    setForm({
      name: bike.name,
      bikeCode: bike.bikeCode,
      serialNumber: bike.serialNumber ?? '',
      startingMiles: String(bike.startingMiles),
    })
    setPictureFile(null)
    setPendingRideCount(null)
    setError('')
    setSuccess('')
  }

  function buildRequest(extra: Partial<UpsertBikeRequest> = {}): UpsertBikeRequest {
    return {
      name: form.name.trim(),
      bikeCode: form.bikeCode,
      serialNumber: form.serialNumber.trim() === '' ? null : form.serialNumber.trim(),
      startingMiles: Number(form.startingMiles),
      ...extra,
    }
  }

  function validate(): string | null {
    if (form.name.trim() === '') return 'Name is required.'
    if (!BIKE_CODE_PATTERN.test(form.bikeCode)) return 'Bike ID must be exactly 4 letters (A-Z).'
    const miles = Number(form.startingMiles)
    if (form.startingMiles.trim() === '' || Number.isNaN(miles) || miles < 0) {
      return 'Starting miles must be 0 or greater.'
    }
    return null
  }

  async function onSubmit(event: React.FormEvent<HTMLFormElement>): Promise<void> {
    event.preventDefault()
    setError('')
    setSuccess('')

    const problem = validate()
    if (problem) {
      setError(problem)
      return
    }

    if (editingId === null && bikes.length === 0) {
      // First bike: offer to claim existing rides before saving.
      try {
        const history = await getRideHistory({ page: 1, pageSize: 1 })
        const rideCount = history.summaries.allTime.rideCount
        if (rideCount > 0) {
          setPendingRideCount(rideCount)
          return
        }
      } catch {
        // Could not count rides; fall through and save without the offer.
      }
    }

    await save(undefined)
  }

  async function save(assignPastRides: boolean | undefined): Promise<void> {
    setPendingRideCount(null)

    let picture: Blob | null = null
    if (pictureFile) {
      try {
        picture = await shrinkImage(pictureFile)
      } catch (shrinkError) {
        setError(shrinkError instanceof ImageRejectedError ? shrinkError.message : 'Picture could not be processed.')
        return
      }
    }

    const existing = bikes.find((b) => b.bikeId === editingId)
    let saved: Bike
    let assigned = 0

    if (editingId === null) {
      const result = await createBike(buildRequest({ assignPastRides }))
      if (!result.ok || !result.data) {
        setError(result.error?.message ?? 'Failed to save bike.')
        return
      }
      saved = result.data.bike
      assigned = result.data.assignedRideCount
    } else {
      const result = await updateBike(editingId, buildRequest({ isRetired: existing?.isRetired }))
      if (!result.ok || !result.data) {
        setError(result.error?.message ?? 'Failed to save bike.')
        return
      }
      saved = result.data
    }

    if (picture) {
      const upload = await uploadBikePicture(saved.bikeId, picture, pictureFile?.name ?? 'bike.jpg')
      if (!upload.ok) {
        setError(upload.error?.message ?? 'Bike saved, but the picture upload failed.')
      } else {
        saved = { ...saved, hasPicture: true, version: saved.version + 1 }
      }
    }

    setBikes((current) =>
      editingId === null ? [...current, saved] : current.map((b) => (b.bikeId === saved.bikeId ? saved : b))
    )
    setSuccess(assigned > 0 ? `Bike saved. ${assigned} rides assigned.` : 'Bike saved.')
    resetForm()
  }

  async function onToggleRetired(bike: Bike): Promise<void> {
    setError('')
    setSuccess('')
    const result = await updateBike(bike.bikeId, {
      name: bike.name,
      bikeCode: bike.bikeCode,
      serialNumber: bike.serialNumber ?? null,
      startingMiles: bike.startingMiles,
      isRetired: !bike.isRetired,
    })
    if (result.ok && result.data) {
      const updated = result.data
      setBikes((current) => current.map((b) => (b.bikeId === updated.bikeId ? updated : b)))
    } else {
      setError(result.error?.message ?? 'Failed to update bike.')
    }
  }

  async function onDelete(bike: Bike): Promise<void> {
    setError('')
    setSuccess('')
    if (!window.confirm(`Delete ${bike.name}?`)) {
      return
    }
    const result = await deleteBike(bike.bikeId)
    if (result.ok) {
      setBikes((current) => current.filter((b) => b.bikeId !== bike.bikeId))
    } else {
      setError(result.error?.message ?? 'Failed to delete bike.')
    }
  }

  return (
    <main className="bikes-page">
      <h1>Your bikes</h1>
      <p className="bikes-page-intro">
        <Link to="/settings">← Settings</Link>
      </p>

      {error ? <p role="alert" className="bikes-page-error">{error}</p> : null}
      {success ? <p role="status" className="bikes-page-success">{success}</p> : null}

      {loaded && bikes.length === 0 ? <p>No bikes yet. Add your first one below.</p> : null}

      <ul className="bikes-list">
        {bikes.map((bike) => (
          <li key={bike.bikeId} className={`bike-card${bike.isRetired ? ' bike-card-retired' : ''}`}>
            <div className="bike-card-picture" aria-hidden="true">
              {bike.hasPicture ? <img src={getBikePictureUrl(bike.bikeId, bike.version)} alt="" /> : <span>🚲</span>}
            </div>
            <div className="bike-card-body">
              <h2>{bike.name}</h2>
              <p>
                <Link to={`/bikes/${bike.bikeId}`} className="bike-card-code">{bike.bikeCode}</Link>
                {bike.isRetired ? <span className="bike-card-badge">Retired</span> : null}
              </p>
              <p className="bike-card-miles">{formatMiles(bike.totalMiles)} mi</p>
              <div className="bike-card-actions">
                <button type="button" onClick={() => startEdit(bike)} aria-label={`Edit ${bike.name}`}>Edit</button>
                <button type="button" onClick={() => void onToggleRetired(bike)} aria-label={`${bike.isRetired ? 'Un-retire' : 'Retire'} ${bike.name}`}>
                  {bike.isRetired ? 'Un-retire' : 'Retire'}
                </button>
                <button type="button" onClick={() => void onDelete(bike)} aria-label={`Delete ${bike.name}`}>Delete</button>
              </div>
            </div>
          </li>
        ))}
      </ul>

      <form className="bikes-form" onSubmit={(event) => void onSubmit(event)}>
        <h2>{editingId === null ? 'Add a bike' : 'Edit bike'}</h2>
        <label htmlFor="bike-name">Name</label>
        <input id="bike-name" maxLength={60} value={form.name} onChange={(e) => setForm({ ...form, name: e.target.value })} />

        <label htmlFor="bike-code">Bike ID (4 letters)</label>
        <input
          id="bike-code"
          maxLength={4}
          value={form.bikeCode}
          onChange={(e) => setForm({ ...form, bikeCode: e.target.value.toUpperCase() })}
        />

        <label htmlFor="bike-serial">Serial number (optional)</label>
        <input id="bike-serial" maxLength={60} value={form.serialNumber} onChange={(e) => setForm({ ...form, serialNumber: e.target.value })} />

        <label htmlFor="bike-start">Starting miles</label>
        <input id="bike-start" type="number" min="0" step="0.1" value={form.startingMiles} onChange={(e) => setForm({ ...form, startingMiles: e.target.value })} />

        <label htmlFor="bike-picture">Picture (optional)</label>
        <input
          id="bike-picture"
          type="file"
          accept="image/jpeg,image/png,image/webp"
          onChange={(e) => setPictureFile(e.target.files?.[0] ?? null)}
        />

        {pendingRideCount !== null ? (
          <div role="group" aria-label="Assign past rides" className="bikes-form-prompt">
            <p>You have {pendingRideCount} existing rides. Assign them all to this bike?</p>
            <button type="button" onClick={() => void save(true)}>Yes, assign all</button>
            <button type="button" onClick={() => void save(false)}>No, leave them unassigned</button>
          </div>
        ) : (
          <div className="bikes-form-actions">
            <button type="submit">Save bike</button>
            {editingId !== null ? <button type="button" onClick={resetForm}>Cancel</button> : null}
          </div>
        )}
      </form>
    </main>
  )
}
