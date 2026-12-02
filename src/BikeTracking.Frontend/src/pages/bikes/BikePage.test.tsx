import { beforeEach, describe, expect, it, vi } from 'vitest'
import { MemoryRouter, Route, Routes } from 'react-router-dom'
import { render, screen } from '@testing-library/react'
import { BikePage } from './BikePage'
import * as bikesApi from '../../services/bikes-api'

vi.mock('../../services/bikes-api', () => ({
  getBike: vi.fn(),
  getBikePictureUrl: vi.fn(() => '/pic.jpg'),
}))

const mockGetBike = vi.mocked(bikesApi.getBike)

const bike: bikesApi.Bike = {
  bikeId: 7, name: 'Commuter', bikeCode: 'COMM', serialNumber: 'SN-123', hasPicture: false,
  startingMiles: 100, rideMiles: 25.5, totalMiles: 125.5, rideCount: 4, isRetired: false, version: 1,
}

function renderAt(path: string) {
  return render(
    <MemoryRouter initialEntries={[path]}>
      <Routes>
        <Route path="/bikes/:bikeId" element={<BikePage />} />
      </Routes>
    </MemoryRouter>
  )
}

describe('BikePage', () => {
  beforeEach(() => vi.clearAllMocks())

  it('shows name, ID, serial and total miles', async () => {
    mockGetBike.mockResolvedValue({ ok: true, status: 200, data: bike })
    renderAt('/bikes/7')

    expect(await screen.findByRole('heading', { name: 'Commuter' })).toBeInTheDocument()
    expect(screen.getByText('COMM')).toBeInTheDocument()
    expect(screen.getByText('SN-123')).toBeInTheDocument()
    expect(screen.getByText('125.5')).toBeInTheDocument()
    expect(mockGetBike).toHaveBeenCalledWith(7)
  })

  it('shows a placeholder when there is no picture and the picture when there is', async () => {
    mockGetBike.mockResolvedValue({ ok: true, status: 200, data: bike })
    const { unmount } = renderAt('/bikes/7')
    expect(await screen.findByTestId('bike-picture-placeholder')).toBeInTheDocument()
    unmount()

    mockGetBike.mockResolvedValue({ ok: true, status: 200, data: { ...bike, hasPicture: true } })
    renderAt('/bikes/7')
    expect(await screen.findByRole('img', { name: /commuter/i })).toHaveAttribute('src', '/pic.jpg')
  })

  it('shows a retired badge for retired bikes', async () => {
    mockGetBike.mockResolvedValue({ ok: true, status: 200, data: { ...bike, isRetired: true } })
    renderAt('/bikes/7')

    expect(await screen.findByText('Retired')).toBeInTheDocument()
  })

  it('shows a not-found message', async () => {
    mockGetBike.mockResolvedValue({ ok: false, status: 404, error: { code: 'NOT_FOUND', message: 'Bike was not found.' } })
    renderAt('/bikes/99')

    expect(await screen.findByText('Bike was not found.')).toBeInTheDocument()
  })
})
