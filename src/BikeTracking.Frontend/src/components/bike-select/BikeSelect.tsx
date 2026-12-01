import type { Bike } from '../../services/bikes-api'

interface BikeSelectProps {
  id: string
  label?: string
  /** Every bike the rider has (retired included); retired ones only show when already selected. */
  bikes: Bike[]
  value: number | null
  onChange: (bikeId: number | null) => void
  disabled?: boolean
}

export function BikeSelect({ id, label = 'Bike', bikes, value, onChange, disabled }: BikeSelectProps) {
  const options = bikes.filter((bike) => !bike.isRetired || bike.bikeId === value)

  return (
    <>
      <label htmlFor={id}>{label}</label>
      <select
        id={id}
        value={value ?? ''}
        disabled={disabled}
        onChange={(event) => onChange(event.target.value === '' ? null : Number(event.target.value))}
      >
        <option value="">No bike</option>
        {options.map((bike) => (
          <option key={bike.bikeId} value={bike.bikeId}>
            {bike.bikeCode} – {bike.name}
            {bike.isRetired ? ' (retired)' : ''}
          </option>
        ))}
      </select>
    </>
  )
}
