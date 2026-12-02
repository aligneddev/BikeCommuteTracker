import { describe, expect, it, vi } from 'vitest'
import { MemoryRouter } from 'react-router-dom'
import { render, screen } from '@testing-library/react'
import { AppHeader } from './app-header'

vi.mock('../../context/auth-context', () => ({
  useAuth: () => ({ user: { userId: 1, userName: 'Rider' }, logout: vi.fn() }),
}))

describe('AppHeader', () => {
  it('links to the bikes page', () => {
    render(<MemoryRouter><AppHeader /></MemoryRouter>)

    expect(screen.getByRole('link', { name: 'Bikes' })).toHaveAttribute('href', '/bikes')
  })
})
