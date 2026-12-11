export default function ErrorMessage({ children }) {
  return (
    <div className="msg err" role="alert">
      {children}
    </div>
  )
}
