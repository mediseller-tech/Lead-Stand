const timeFormat = new Intl.DateTimeFormat(undefined, { dateStyle: 'medium', timeStyle: 'medium' })
const dateFormat = new Intl.DateTimeFormat(undefined, { dateStyle: 'medium' })

const format = (formatter, iso) => {
  const date = new Date(iso)
  return Number.isNaN(date.getTime()) ? '' : formatter.format(date)
}

export const formatTime = (iso) => format(timeFormat, iso)
export const formatDate = (iso) => format(dateFormat, iso)

export const shortId = (id) => (id ? id.slice(0, 8) : '')

export const formatCount = (n) => (n == null ? '–' : n.toLocaleString())
