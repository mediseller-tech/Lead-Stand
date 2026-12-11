const paths = {
  bolt: <path d="M13 3L5 14h6l-1 7 8-11h-6z" />,
  megaphone: (
    <>
      <path d="M3 11v2a1 1 0 001 1h3l5 4V6L7 10H4a1 1 0 00-1 1z" />
      <path d="M16 8.5a5 5 0 010 7" />
      <path d="M19 6a9 9 0 010 12" />
    </>
  ),
  shield: (
    <>
      <path d="M12 3l7 3v5c0 5-3 8-7 10-4-2-7-5-7-10V6z" />
      <path d="M9 12l2 2 4-4" />
    </>
  ),
  logout: (
    <>
      <path d="M15 4h3a2 2 0 012 2v12a2 2 0 01-2 2h-3" />
      <path d="M10 8l-4 4 4 4" />
      <path d="M6 12h10" />
    </>
  ),
  refresh: (
    <>
      <path d="M20 11a8 8 0 00-14-4L4 9" />
      <path d="M4 4v5h5" />
      <path d="M4 13a8 8 0 0014 4l2-2" />
      <path d="M20 20v-5h-5" />
    </>
  ),
  close: <path d="M6 6l12 12M18 6L6 18" />,
}

export default function Icon({ name, size = 22 }) {
  return (
    <svg
      aria-hidden="true"
      focusable="false"
      width={size}
      height={size}
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth="2"
      strokeLinecap="round"
      strokeLinejoin="round"
    >
      {paths[name]}
    </svg>
  )
}
