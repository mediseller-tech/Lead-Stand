const timeFormat = new Intl.DateTimeFormat(undefined, { dateStyle: 'medium', timeStyle: 'medium' })

export function formatTime(iso) {
  const date = new Date(iso)
  return Number.isNaN(date.getTime()) ? '' : timeFormat.format(date)
}

export const shortId = (id) => (id ? id.slice(0, 8) : '')

export const formatCount = (n) => (n == null ? '–' : n.toLocaleString())
