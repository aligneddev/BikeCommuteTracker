import { describe, expect, it, vi } from 'vitest'
import { fireEvent, render, screen } from '@testing-library/react'
import { BikeSelect } from './BikeSelect'
import { resolveDefaultBikeId } from './resolveDefaultBikeId'
import type { Bike } from '../../services/bikes-api'

function bike(bikeId: number, bikeCode: string, isRetired = false): Bike {
  return {
    bikeId, name: `Bike ${bikeCode}`, bikeCode, hasPicture: false, startingMiles: 0,
    rideMiles: 0, totalMiles: 0, rideCount: 0, isRetired, version: 1,
  }
}

const bikes = [bike(1, 'AAAA'), bike(2, 'BBBB'), bike(3, 'OLDY', true)]

describe('BikeSelect', () => {
  it('offers No bike plus active bikes only', () => {
    render(<BikeSelect id="b" bikes={bikes} value={null} onChange={vi.fn()} />)

    const options = screen.getAllByRole('option').map((o) => o.textContent)
    expect(options).toEqual(['No bike', 'AAAA – Bike AAAA', 'BBBB – Bike BBBB'])
  })

  it('still shows a saved retired bike when it is the current value', () => {
    render(<BikeSelect id="b" bikes={bikes} value={3} onChange={vi.fn()} />)

    expect(screen.getByRole('option', { name: /OLDY.*retired/ })).toBeInTheDocument()
    expect(screen.getByLabelText('Bike')).toHaveValue('3')
  })

  it('reports the chosen bike id, and null for No bike', () => {
    const onChange = vi.fn()
    render(<BikeSelect id="b" bikes={bikes} value={1} onChange={onChange} />)

    fireEvent.change(screen.getByLabelText('Bike'), { target: { value: '2' } })
    fireEvent.change(screen.getByLabelText('Bike'), { target: { value: '' } })

    expect(onChange).toHaveBeenNthCalledWith(1, 2)
    expect(onChange).toHaveBeenNthCalledWith(2, null)
  })
})

describe('resolveDefaultBikeId', () => {
  it('prefers the preset bike over the last used bike', () => {
    expect(resolveDefaultBikeId(bikes, 2, 1)).toBe(2)
  })

  it('falls back to the last used bike, then none', () => {
    expect(resolveDefaultBikeId(bikes, null, 1)).toBe(1)
    expect(resolveDefaultBikeId(bikes, null, null)).toBeNull()
  })

  it('never defaults to a retired or unknown bike', () => {
    expect(resolveDefaultBikeId(bikes, 3, 99)).toBeNull()
    expect(resolveDefaultBikeId(bikes, 3, 1)).toBe(1)
  })
})
