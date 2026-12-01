import { beforeEach, describe, expect, it, vi } from 'vitest'
import { MemoryRouter } from 'react-router-dom'
import { fireEvent, render, screen, waitFor } from '@testing-library/react'
import { BikesPage } from './BikesPage'
import * as bikesApi from '../../services/bikes-api'
import * as ridesService from '../../services/ridesService'
import * as shrink from '../../utils/shrinkImage'

vi.mock('../../services/bikes-api', () => ({
  getBikes: vi.fn(),
  createBike: vi.fn(),
  updateBike: vi.fn(),
  deleteBike: vi.fn(),
  uploadBikePicture: vi.fn(),
  deleteBikePicture: vi.fn(),
  getBikePictureUrl: vi.fn(() => '/pic.jpg'),
}))
vi.mock('../../services/ridesService', () => ({ getRideHistory: vi.fn() }))
vi.mock('../../utils/shrinkImage', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../../utils/shrinkImage')>()),
  shrinkImage: vi.fn(),
}))

const mockGetBikes = vi.mocked(bikesApi.getBikes)
const mockCreate = vi.mocked(bikesApi.createBike)
const mockUpdate = vi.mocked(bikesApi.updateBike)
const mockDelete = vi.mocked(bikesApi.deleteBike)
const mockUpload = vi.mocked(bikesApi.uploadBikePicture)
const mockHistory = vi.mocked(ridesService.getRideHistory)
const mockShrink = vi.mocked(shrink.shrinkImage)

const commuter: bikesApi.Bike = {
  bikeId: 1, name: 'Commuter', bikeCode: 'COMM', serialNumber: 'SN1', hasPicture: false,
  startingMiles: 100, rideMiles: 10, totalMiles: 110, rideCount: 2, isRetired: false, version: 1,
}

function ok<T>(data: T) {
  return { ok: true, status: 200, data }
}

function history(rideCount: number) {
  return { summaries: { allTime: { miles: 0, rideCount, period: 'allTime' } } } as Awaited<ReturnType<typeof ridesService.getRideHistory>>
}

function renderPage() {
  return render(<MemoryRouter><BikesPage /></MemoryRouter>)
}

async function fillAndSubmit(name: string, code: string, startingMiles = '0') {
  fireEvent.change(await screen.findByLabelText(/^name/i), { target: { value: name } })
  fireEvent.change(screen.getByLabelText(/bike id/i), { target: { value: code } })
  fireEvent.change(screen.getByLabelText(/starting miles/i), { target: { value: startingMiles } })
  fireEvent.click(screen.getByRole('button', { name: /save bike/i }))
}

describe('BikesPage', () => {
  beforeEach(() => {
    vi.clearAllMocks()
    mockGetBikes.mockResolvedValue(ok({ bikes: [commuter] }))
    mockHistory.mockResolvedValue(history(0))
  })

  it('lists bikes with code link and total miles', async () => {
    renderPage()

    expect(await screen.findByText('Commuter')).toBeInTheDocument()
    expect(screen.getByRole('link', { name: 'COMM' })).toHaveAttribute('href', '/bikes/1')
    expect(screen.getByText(/110/)).toBeInTheDocument()
  })

  it('uppercases the bike id as the rider types', async () => {
    renderPage()

    const input = await screen.findByLabelText(/bike id/i)
    fireEvent.change(input, { target: { value: 'road' } })

    expect(input).toHaveValue('ROAD')
  })

  it('adds a bike (not the first) and shows it in the list', async () => {
    const road = { ...commuter, bikeId: 2, name: 'Roadie', bikeCode: 'ROAD' }
    mockCreate.mockResolvedValue(ok({ bike: road, assignedRideCount: 0 }))
    renderPage()

    await fillAndSubmit('Roadie', 'road')

    await waitFor(() => expect(mockCreate).toHaveBeenCalledWith(
      expect.objectContaining({ name: 'Roadie', bikeCode: 'ROAD', startingMiles: 0 })))
    expect(await screen.findByText('Roadie')).toBeInTheDocument()
  })

  it('shows the server message for a duplicate id', async () => {
    mockCreate.mockResolvedValue({ ok: false, status: 409, error: { code: 'DUPLICATE_BIKE_CODE', message: 'You already have a bike with this ID.' } })
    renderPage()

    await fillAndSubmit('Other', 'COMM')

    expect(await screen.findByText('You already have a bike with this ID.')).toBeInTheDocument()
  })

  it('rejects a malformed id client-side without calling the API', async () => {
    renderPage()

    await fillAndSubmit('Other', 'AB1')

    expect(await screen.findByText(/exactly 4 letters/i)).toBeInTheDocument()
    expect(mockCreate).not.toHaveBeenCalled()
  })

  it('edits a bike name', async () => {
    mockUpdate.mockResolvedValue(ok({ ...commuter, name: 'Daily' }))
    renderPage()

    fireEvent.click(await screen.findByRole('button', { name: /edit commuter/i }))
    fireEvent.change(screen.getByLabelText(/^name/i), { target: { value: 'Daily' } })
    fireEvent.click(screen.getByRole('button', { name: /save bike/i }))

    await waitFor(() => expect(mockUpdate).toHaveBeenCalledWith(1, expect.objectContaining({ name: 'Daily', bikeCode: 'COMM' })))
    expect(await screen.findByText('Daily')).toBeInTheDocument()
  })

  it('retires a bike', async () => {
    mockUpdate.mockResolvedValue(ok({ ...commuter, isRetired: true }))
    renderPage()

    fireEvent.click(await screen.findByRole('button', { name: /retire commuter/i }))

    await waitFor(() => expect(mockUpdate).toHaveBeenCalledWith(1, expect.objectContaining({ isRetired: true })))
    expect(await screen.findByText(/retired/i)).toBeInTheDocument()
  })

  it('shows the references message when delete is refused', async () => {
    vi.spyOn(window, 'confirm').mockReturnValue(true)
    mockDelete.mockResolvedValue({ ok: false, status: 409, error: { code: 'BIKE_HAS_REFERENCES', message: 'Retire it instead.' } })
    renderPage()

    fireEvent.click(await screen.findByRole('button', { name: /delete commuter/i }))

    expect(await screen.findByText('Retire it instead.')).toBeInTheDocument()
    expect(screen.getByText('Commuter')).toBeInTheDocument()
  })

  it('removes a bike after a confirmed delete', async () => {
    vi.spyOn(window, 'confirm').mockReturnValue(true)
    mockDelete.mockResolvedValue({ ok: true, status: 204 })
    renderPage()

    fireEvent.click(await screen.findByRole('button', { name: /delete commuter/i }))

    await waitFor(() => expect(screen.queryByText('Commuter')).not.toBeInTheDocument())
  })

  it('uploads a shrunken picture after creating a bike', async () => {
    const road = { ...commuter, bikeId: 2, name: 'Roadie', bikeCode: 'ROAD' }
    const shrunk = new Blob(['x'], { type: 'image/jpeg' })
    mockShrink.mockResolvedValue(shrunk)
    mockCreate.mockResolvedValue(ok({ bike: road, assignedRideCount: 0 }))
    mockUpload.mockResolvedValue({ ok: true, status: 204 })
    renderPage()

    fireEvent.change(await screen.findByLabelText(/picture/i), { target: { files: [new File(['x'], 'b.png', { type: 'image/png' })] } })
    await fillAndSubmit('Roadie', 'ROAD')

    await waitFor(() => expect(mockUpload).toHaveBeenCalledWith(2, shrunk, 'b.png'))
  })

  it('shows a picture error from the shrink step and does not create the bike', async () => {
    mockShrink.mockRejectedValue(new shrink.ImageRejectedError('Picture must be 10 MB or smaller.'))
    renderPage()

    fireEvent.change(await screen.findByLabelText(/picture/i), { target: { files: [new File(['x'], 'b.png', { type: 'image/png' })] } })
    await fillAndSubmit('Roadie', 'ROAD')

    expect(await screen.findByText('Picture must be 10 MB or smaller.')).toBeInTheDocument()
    expect(mockCreate).not.toHaveBeenCalled()
  })
})

describe('BikesPage first-bike backfill prompt', () => {
  beforeEach(() => {
    vi.clearAllMocks()
    mockGetBikes.mockResolvedValue(ok({ bikes: [] }))
  })

  it('asks to assign past rides for the first bike when rides exist, and sends true on yes', async () => {
    mockHistory.mockResolvedValue(history(20))
    mockCreate.mockResolvedValue(ok({ bike: commuter, assignedRideCount: 20 }))
    renderPage()

    await fillAndSubmit('Commuter', 'COMM')
    expect(await screen.findByText(/20 existing rides/i)).toBeInTheDocument()
    expect(mockCreate).not.toHaveBeenCalled()
    fireEvent.click(screen.getByRole('button', { name: /yes, assign/i }))

    await waitFor(() => expect(mockCreate).toHaveBeenCalledWith(expect.objectContaining({ assignPastRides: true })))
    expect(await screen.findByText(/20 rides assigned/i)).toBeInTheDocument()
  })

  it('sends false when the rider declines', async () => {
    mockHistory.mockResolvedValue(history(20))
    mockCreate.mockResolvedValue(ok({ bike: commuter, assignedRideCount: 0 }))
    renderPage()

    await fillAndSubmit('Commuter', 'COMM')
    fireEvent.click(await screen.findByRole('button', { name: /no, leave/i }))

    await waitFor(() => expect(mockCreate).toHaveBeenCalledWith(expect.objectContaining({ assignPastRides: false })))
  })

  it('does not ask when the first bike is added and there are no rides', async () => {
    mockHistory.mockResolvedValue(history(0))
    mockCreate.mockResolvedValue(ok({ bike: commuter, assignedRideCount: 0 }))
    renderPage()

    await fillAndSubmit('Commuter', 'COMM')

    await waitFor(() => expect(mockCreate).toHaveBeenCalled())
    expect(screen.queryByText(/existing rides/i)).not.toBeInTheDocument()
  })

  it('does not ask when a bike already exists', async () => {
    mockGetBikes.mockResolvedValue(ok({ bikes: [commuter] }))
    mockHistory.mockResolvedValue(history(20))
    mockCreate.mockResolvedValue(ok({ bike: { ...commuter, bikeId: 2, bikeCode: 'ROAD' }, assignedRideCount: 0 }))
    renderPage()

    await fillAndSubmit('Roadie', 'ROAD')

    await waitFor(() => expect(mockCreate).toHaveBeenCalled())
    expect(screen.queryByText(/existing rides/i)).not.toBeInTheDocument()
  })
})
