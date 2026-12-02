import { describe, expect, it } from 'vitest'
import { MemoryRouter } from 'react-router-dom'
import { render, screen } from '@testing-library/react'
import { BikePieChart } from './BikePieChart'
import type { MilesByBikeItem } from '../../services/bikes-api'

const items: MilesByBikeItem[] = [
  { bikeId: 1, bikeCode: 'COMM', name: 'Commuter', miles: 75 },
  { bikeId: 2, bikeCode: 'ROAD', name: 'Roadie', miles: 15 },
  { bikeId: null, bikeCode: 'Unassigned', name: 'Unassigned', miles: 10 },
]

function renderChart(data: MilesByBikeItem[]) {
  return render(<MemoryRouter><BikePieChart title="Miles by bike" items={data} /></MemoryRouter>)
}

describe('BikePieChart', () => {
  it('lists every slice with miles and share', () => {
    renderChart(items)

    expect(screen.getByText('75 mi (75%)')).toBeInTheDocument()
    expect(screen.getByText('15 mi (15%)')).toBeInTheDocument()
    expect(screen.getByText('10 mi (10%)')).toBeInTheDocument()
  })

  it('links each bike ID label to its bike page', () => {
    renderChart(items)

    expect(screen.getByRole('link', { name: 'COMM' })).toHaveAttribute('href', '/bikes/1')
    expect(screen.getByRole('link', { name: 'ROAD' })).toHaveAttribute('href', '/bikes/2')
  })

  it('shows Unassigned as plain text, not a link', () => {
    renderChart(items)

    expect(screen.getByText('Unassigned')).toBeInTheDocument()
    expect(screen.queryByRole('link', { name: 'Unassigned' })).not.toBeInTheDocument()
  })

  it('shows an empty state with a link to add a bike', () => {
    renderChart([])

    expect(screen.getByText(/no bike miles yet/i)).toBeInTheDocument()
    expect(screen.getByRole('link', { name: /add a bike/i })).toHaveAttribute('href', '/bikes')
  })
})
