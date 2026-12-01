import { Link } from 'react-router-dom'
import { Cell, Pie, PieChart, ResponsiveContainer, Tooltip } from 'recharts'
import type { MilesByBikeItem } from '../../services/bikes-api'
import './BikePieChart.css'

const SLICE_COLORS = ['#1d4f91', '#2a9d8f', '#f97316', '#7c3aed', '#e11d48', '#ca8a04', '#0891b2', '#4d7c0f']
const UNASSIGNED_COLOR = '#94a3b8'

interface BikePieChartProps {
  title: string
  items: MilesByBikeItem[]
}

function formatMiles(miles: number): string {
  return miles.toLocaleString('en-US', { maximumFractionDigits: 1 })
}

/**
 * Pie of miles per bike. The legend below doubles as the accessible label list: each
 * bike's 4-letter ID links to its page; the "Unassigned" slice has no page to open.
 */
export function BikePieChart({ title, items }: BikePieChartProps) {
  const total = items.reduce((sum, item) => sum + item.miles, 0)
  const colorFor = (item: MilesByBikeItem, index: number) =>
    item.bikeId === null ? UNASSIGNED_COLOR : SLICE_COLORS[index % SLICE_COLORS.length]

  return (
    <section className="bike-pie-chart" aria-label={title} data-testid="bike-pie-chart">
      <h2>{title}</h2>

      {items.length === 0 || total <= 0 ? (
        <p className="bike-pie-chart-empty">
          No bike miles yet. <Link to="/bikes">Add a bike</Link> and assign rides to it.
        </p>
      ) : (
        <div className="bike-pie-chart-body">
          <div className="bike-pie-chart-plot" role="img" aria-label={`${title} pie chart`}>
            <ResponsiveContainer width="100%" height={220}>
              <PieChart>
                <Pie data={items} dataKey="miles" nameKey="bikeCode" innerRadius={50} outerRadius={90}>
                  {items.map((item, index) => (
                    <Cell key={item.bikeId ?? 'unassigned'} fill={colorFor(item, index)} />
                  ))}
                </Pie>
                <Tooltip formatter={(value) => `${formatMiles(Number(value))} mi`} />
              </PieChart>
            </ResponsiveContainer>
          </div>

          <ul className="bike-pie-chart-legend">
            {items.map((item, index) => (
              <li key={item.bikeId ?? 'unassigned'}>
                <span className="bike-pie-chart-swatch" style={{ background: colorFor(item, index) }} aria-hidden="true" />
                {item.bikeId === null ? (
                  <span className="bike-pie-chart-label">{item.bikeCode}</span>
                ) : (
                  <Link className="bike-pie-chart-label" to={`/bikes/${item.bikeId}`} title={item.name}>
                    {item.bikeCode}
                  </Link>
                )}
                <span className="bike-pie-chart-miles">
                  {formatMiles(item.miles)} mi ({Math.round((item.miles / total) * 100)}%)
                </span>
              </li>
            ))}
          </ul>
        </div>
      )}
    </section>
  )
}
