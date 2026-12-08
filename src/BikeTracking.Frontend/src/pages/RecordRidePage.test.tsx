import { describe, it, expect, vi, beforeEach } from 'vitest'
import { render, screen, fireEvent, waitFor } from '@testing-library/react'
import { BrowserRouter } from 'react-router-dom'
import { RecordRidePage } from '../pages/RecordRidePage'

vi.mock('../services/ridesService', () => ({
  getGasPrice: vi.fn(),
  getRideWeather: vi.fn(),
  getRidePresets: vi.fn(),
  recordRide: vi.fn(),
  COMPASS_DIRECTIONS: ['North', 'NE', 'East', 'SE', 'South', 'SW', 'West', 'NW'],
}))

vi.mock('../services/bikes-api', () => ({
  getBikes: vi.fn(),
}))

vi.mock('../utils/windResistance', () => ({
  suggestDifficulty: vi.fn().mockReturnValue(null),
}))

vi.mock('../services/pwa/bootstrap', () => ({
  getPwaSnapshot: vi.fn(() => ({
    launchContext: {
      mode: 'browser_tab',
      isOnline: true,
      platform: 'windows',
      browserFamily: 'chrome',
      appVersion: 'test',
    },
    installationState: {
      isInstallSupported: true,
      installPromptAvailable: false,
      status: 'available',
      lastTransitionAtUtc: '2026-05-20T00:00:00.000Z',
    },
    updateState: {
      status: 'idle',
      lastCheckedAtUtc: '2026-05-20T00:00:00.000Z',
    },
  })),
  subscribePwaSnapshot: vi.fn(() => () => undefined),
}))

import * as ridesService from '../services/ridesService'
import * as pwaBootstrap from '../services/pwa/bootstrap'
import * as bikesApi from '../services/bikes-api'

const mockGetGasPrice = vi.mocked(ridesService.getGasPrice)
const mockGetRideWeather = vi.mocked(ridesService.getRideWeather)
const mockGetRidePresets = vi.mocked(ridesService.getRidePresets)
const mockRecordRide = vi.mocked(ridesService.recordRide)
const mockGetPwaSnapshot = vi.mocked(pwaBootstrap.getPwaSnapshot)
const mockGetBikes = vi.mocked(bikesApi.getBikes)

function testBike(bikeId: number, bikeCode: string, isRetired = false): bikesApi.Bike {
  return {
    bikeId, name: `Bike ${bikeCode}`, bikeCode, hasPicture: false, startingMiles: 0,
    rideMiles: 0, totalMiles: 0, rideCount: 0, isRetired, version: 1,
  }
}

describe('RecordRidePage', () => {
  beforeEach(() => {
    vi.clearAllMocks()
    mockGetBikes.mockResolvedValue({ ok: true, status: 200, data: { bikes: [] } })
    mockGetGasPrice.mockResolvedValue({
      date: new Date().toISOString().slice(0, 10),
      pricePerGallon: null,
      isAvailable: false,
      dataSource: null,
      grade: 'Regular',
    })
    mockGetRidePresets.mockResolvedValue({
      presets: [],
      generatedAtUtc: new Date().toISOString(),
    })
    mockGetRideWeather.mockResolvedValue({
      rideDateTimeLocal: new Date().toISOString(),
      temperature: undefined,
      windSpeedMph: undefined,
      windDirectionDeg: undefined,
      relativeHumidityPercent: undefined,
      cloudCoverPercent: undefined,
      precipitationType: undefined,
      isAvailable: false,
    })

    mockGetPwaSnapshot.mockReturnValue({
      launchContext: {
        mode: 'browser_tab',
        isOnline: true,
        platform: 'windows',
        browserFamily: 'chrome',
        appVersion: 'test',
      },
      installationState: {
        isInstallSupported: true,
        installPromptAvailable: false,
        status: 'available',
        lastTransitionAtUtc: '2026-05-20T00:00:00.000Z',
      },
      updateState: {
        status: 'idle',
        lastCheckedAtUtc: '2026-05-20T00:00:00.000Z',
      },
    })
  })

  it('shows offline installed-mode guard and blocks ride submission', async () => {
    mockGetPwaSnapshot.mockReturnValue({
      launchContext: {
        mode: 'installed_window',
        isOnline: false,
        platform: 'windows',
        browserFamily: 'chrome',
        appVersion: 'test',
      },
      installationState: {
        isInstallSupported: true,
        installPromptAvailable: false,
        status: 'installed',
        lastTransitionAtUtc: '2026-05-20T00:00:00.000Z',
      },
      updateState: {
        status: 'idle',
        lastCheckedAtUtc: '2026-05-20T00:00:00.000Z',
      },
    })

    render(
      <BrowserRouter>
        <RecordRidePage />
      </BrowserRouter>
    )

    expect(await screen.findByText(/connectivity required/i)).toBeVisible()

    await waitFor(() => {
      expect(screen.getByRole('button', { name: /record ride/i })).toBeDisabled()
      expect(screen.getByRole('button', { name: /load weather/i })).toBeDisabled()
    })
  })

  it('renders form fields', async () => {
    render(
      <BrowserRouter>
        <RecordRidePage />
      </BrowserRouter>
    )

    await waitFor(() => {
      expect(screen.getByLabelText(/date & time/i)).toBeInTheDocument()
      expect(screen.getByLabelText(/miles/i)).toBeInTheDocument()
      expect(screen.getByLabelText(/notes/i)).toBeInTheDocument()
      expect(screen.getByRole('button', { name: /record ride/i })).toBeInTheDocument()
    })
  })

  it('links Ride Preset setup to the settings page route', async () => {
    render(
      <BrowserRouter>
        <RecordRidePage />
      </BrowserRouter>
    )

    const link = await screen.findByRole('link', { name: /ride preset/i })
    expect(link).toHaveAttribute('href', '/settings')
  })

  it('loads ride presets and does not render legacy quick options section', async () => {
    mockGetRidePresets.mockResolvedValue({
      presets: [
        {
          presetId: 10,
          name: 'Morning Commute',
          primaryDirection: 'SW',
          periodTag: 'morning',
          exactStartTimeLocal: '07:45',
          durationMinutes: 34,
          miles: 7.2,
          lastUsedAtUtc: null,
          updatedAtUtc: new Date().toISOString(),
        },
      ],
      generatedAtUtc: new Date().toISOString(),
    })

    render(
      <BrowserRouter>
        <RecordRidePage />
      </BrowserRouter>
    )

    await waitFor(() => {
      expect(mockGetRidePresets).toHaveBeenCalled()
      expect(screen.getByLabelText(/ride preset/i)).toBeInTheDocument()
    })

    expect(screen.queryByText(/quick ride options/i)).not.toBeInTheDocument()
  })

  it('applies selected preset and loads weather while preserving gas price', async () => {
    mockGetGasPrice.mockResolvedValue({
      date: new Date().toISOString().slice(0, 10),
      pricePerGallon: 3.55,
      isAvailable: true,
      dataSource: 'Source: U.S. Energy Information Administration (EIA)',
      grade: 'Regular',
    })
    mockGetRidePresets.mockResolvedValue({
      presets: [
        {
          presetId: 11,
          name: 'Afternoon Return',
          primaryDirection: 'NE',
          periodTag: 'afternoon',
          exactStartTimeLocal: '17:35',
          durationMinutes: 32,
          miles: 8.6,
          lastUsedAtUtc: null,
          updatedAtUtc: new Date().toISOString(),
        },
      ],
      generatedAtUtc: new Date().toISOString(),
    })
    mockGetRideWeather.mockResolvedValue({
      rideDateTimeLocal: '2026-04-03T17:35:00',
      temperature: 58.2,
      windSpeedMph: 12.4,
      windDirectionDeg: 240,
      relativeHumidityPercent: 81,
      cloudCoverPercent: 72,
      precipitationType: 'rain',
      isAvailable: true,
    })

    render(
      <BrowserRouter>
        <RecordRidePage />
      </BrowserRouter>
    )

    const presetSelector = await screen.findByLabelText(/ride preset/i)
    fireEvent.change(presetSelector, { target: { value: '11' } })

    await waitFor(() => {
      expect(mockGetRideWeather).toHaveBeenCalled()
      expect((screen.getByLabelText(/primary direction of travel/i) as HTMLSelectElement).value).toBe('NE')
      expect((screen.getByLabelText(/duration/i) as HTMLInputElement).value).toBe('32')
      expect((screen.getByLabelText(/miles/i) as HTMLInputElement).value).toBe('8.6')
      expect((screen.getByLabelText(/date & time/i) as HTMLInputElement).value).toContain('T17:35')
      expect((screen.getByLabelText(/gas price/i) as HTMLInputElement).value).toBe('3.55')
    })
  })

  it('defaults date/time to now format', async () => {
    const now = new Date()

    render(
      <BrowserRouter>
        <RecordRidePage />
      </BrowserRouter>
    )

    await waitFor(() => {
      const input = screen.getByLabelText(/date & time/i) as HTMLInputElement
      expect(input.value).toMatch(/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$/)
      const utcDateHour = now.toISOString().slice(0, 13)
      expect(input.value).toContain(utcDateHour)
    })
  })

  it('calls getGasPrice on initial load and uses available value', async () => {
    mockGetGasPrice.mockResolvedValue({
      date: new Date().toISOString().slice(0, 10),
      pricePerGallon: 3.2222,
      isAvailable: true,
      dataSource: 'Source: U.S. Energy Information Administration (EIA)',
      grade: 'Regular',
    })

    render(
      <BrowserRouter>
        <RecordRidePage />
      </BrowserRouter>
    )

    await waitFor(() => {
      expect(mockGetGasPrice).toHaveBeenCalled()
      const gasPriceInput = screen.getByLabelText(/gas price/i) as HTMLInputElement
      expect(gasPriceInput.value).toBe('3.2222')
      expect(screen.getByText('Source: U.S. Energy Information Administration (EIA)')).toBeInTheDocument()
    })
  })

  it('allows empty gas price and omits it on submit', async () => {
    mockRecordRide.mockResolvedValue({
      rideId: 50,
      riderId: 1,
      savedAtUtc: new Date().toISOString(),
      eventStatus: 'Queued',
    })

    render(
      <BrowserRouter>
        <RecordRidePage />
      </BrowserRouter>
    )

    await waitFor(() => {
      const milesInput = screen.getByLabelText(/miles/i) as HTMLInputElement
      fireEvent.change(milesInput, { target: { value: '10' } })
    })

    const gasPriceInput = screen.getByLabelText(/gas price/i) as HTMLInputElement
    fireEvent.change(gasPriceInput, { target: { value: '' } })

    fireEvent.click(screen.getByRole('button', { name: /record ride/i }))

    await waitFor(() => {
      expect(mockRecordRide).toHaveBeenCalledWith(
        expect.not.objectContaining({ gasPricePerGallon: expect.anything() })
      )
    })
  })

  it('loads weather into fields when Load Weather is clicked', async () => {
    mockGetRideWeather.mockResolvedValue({
      rideDateTimeLocal: '2026-04-03T08:00:00',
      temperature: 58.2,
      windSpeedMph: 12.4,
      windDirectionDeg: 240,
      relativeHumidityPercent: 81,
      cloudCoverPercent: 72,
      precipitationType: 'rain',
      isAvailable: true,
    })

    render(
      <BrowserRouter>
        <RecordRidePage />
      </BrowserRouter>
    )

    await waitFor(() => {
      expect(screen.getByRole('button', { name: /load weather/i })).toBeInTheDocument()
    })

    fireEvent.click(screen.getByRole('button', { name: /load weather/i }))

    await waitFor(() => {
      expect(mockGetRideWeather).toHaveBeenCalled()
      expect((screen.getByLabelText(/temperature/i) as HTMLInputElement).value).toBe('58.2')
      expect((screen.getByLabelText(/wind speed/i) as HTMLInputElement).value).toBe('12.4')
      expect((screen.getByLabelText(/wind direction/i) as HTMLInputElement).value).toBe('240')
      expect((screen.getByLabelText(/relative humidity/i) as HTMLInputElement).value).toBe('81')
      expect((screen.getByLabelText(/cloud cover/i) as HTMLInputElement).value).toBe('72')
      expect((screen.getByLabelText(/precipitation type/i) as HTMLInputElement).value).toBe('rain')
    })
  })
  it('after a successful save, scrolls to the top while the bike climbs until the scroll ends', async () => {
    const scrollTo = vi.spyOn(window, 'scrollTo').mockImplementation(() => {})
    Object.defineProperty(window, 'scrollY', { configurable: true, writable: true, value: 600 })
    mockRecordRide.mockResolvedValue({
      rideId: 51,
      riderId: 1,
      savedAtUtc: new Date().toISOString(),
      eventStatus: 'Queued',
    })

    const { container } = render(
      <BrowserRouter>
        <RecordRidePage />
      </BrowserRouter>
    )

    await waitFor(() => {
      fireEvent.change(screen.getByLabelText(/miles/i), { target: { value: '10' } })
    })
    fireEvent.click(screen.getByRole('button', { name: /record ride/i }))

    await waitFor(() => {
      expect(scrollTo).toHaveBeenCalled()
      expect(container.querySelector('.ride-bike-climb')).toBeInTheDocument()
    })

    window.scrollY = 0
    fireEvent.scroll(window)
    fireEvent(window, new Event('scrollend'))

    await waitFor(() => {
      expect(container.querySelector('.ride-bike-climb')).not.toBeInTheDocument()
    })
  })

  describe('bike selection', () => {
    const renderPage = () =>
      render(
        <BrowserRouter>
          <RecordRidePage />
        </BrowserRouter>
      )

    const preset = (bikeId: number | null) => ({
      presetId: 11,
      name: 'Commute',
      primaryDirection: 'NE' as const,
      periodTag: 'afternoon' as const,
      exactStartTimeLocal: '17:35',
      durationMinutes: 32,
      miles: 8.6,
      lastUsedAtUtc: null,
      updatedAtUtc: new Date().toISOString(),
      bikeId,
    })

    it('hides the bike selector when the rider has no bikes', async () => {
      renderPage()

      await screen.findByLabelText(/miles/i)
      expect(screen.queryByLabelText('Bike')).not.toBeInTheDocument()
    })

    it('defaults to the last used bike and sends bikeId on submit', async () => {
      mockGetBikes.mockResolvedValue({
        ok: true, status: 200,
        data: { bikes: [testBike(1, 'AAAA'), testBike(2, 'BBBB')], lastUsedBikeId: 2 },
      })
      mockRecordRide.mockResolvedValue({ rideId: 9, riderId: 1, savedAtUtc: '', eventStatus: 'Queued' })
      renderPage()

      const select = (await screen.findByLabelText('Bike')) as HTMLSelectElement
      await waitFor(() => expect(select.value).toBe('2'))
      fireEvent.change(screen.getByLabelText(/miles/i), { target: { value: '10' } })
      fireEvent.click(screen.getByRole('button', { name: /record ride/i }))

      await waitFor(() =>
        expect(mockRecordRide).toHaveBeenCalledWith(expect.objectContaining({ bikeId: 2 }))
      )
    })

    it('lets the rider choose No bike, omitting bikeId', async () => {
      mockGetBikes.mockResolvedValue({
        ok: true, status: 200, data: { bikes: [testBike(1, 'AAAA')], lastUsedBikeId: 1 },
      })
      mockRecordRide.mockResolvedValue({ rideId: 9, riderId: 1, savedAtUtc: '', eventStatus: 'Queued' })
      renderPage()

      const select = (await screen.findByLabelText('Bike')) as HTMLSelectElement
      await waitFor(() => expect(select.value).toBe('1'))
      fireEvent.change(select, { target: { value: '' } })
      fireEvent.change(screen.getByLabelText(/miles/i), { target: { value: '10' } })
      fireEvent.click(screen.getByRole('button', { name: /record ride/i }))

      await waitFor(() =>
        expect(mockRecordRide).toHaveBeenCalledWith(expect.not.objectContaining({ bikeId: expect.anything() }))
      )
    })

    it('preselects the preset bike over the last used bike', async () => {
      mockGetBikes.mockResolvedValue({
        ok: true, status: 200,
        data: { bikes: [testBike(1, 'AAAA'), testBike(2, 'BBBB')], lastUsedBikeId: 1 },
      })
      mockGetRidePresets.mockResolvedValue({ presets: [preset(2)], generatedAtUtc: new Date().toISOString() })
      renderPage()

      const select = (await screen.findByLabelText('Bike')) as HTMLSelectElement
      await waitFor(() => expect(select.value).toBe('1'))
      fireEvent.change(await screen.findByLabelText(/ride preset/i), { target: { value: '11' } })

      await waitFor(() => expect(select.value).toBe('2'))
    })

    it('does not offer retired bikes', async () => {
      mockGetBikes.mockResolvedValue({
        ok: true, status: 200, data: { bikes: [testBike(1, 'AAAA'), testBike(3, 'OLDY', true)] },
      })
      renderPage()

      await screen.findByLabelText('Bike')
      expect(screen.queryByRole('option', { name: /OLDY/ })).not.toBeInTheDocument()
    })
  })
})
