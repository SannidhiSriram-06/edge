import { useEffect, useState } from "react"

interface Battery extends EventTarget { readonly charging: boolean }

/** Whether this computer is running on its battery; false where the browser can't say. */
export function useOnBattery(): boolean {
  const [onBattery, setOnBattery] = useState(false)
  useEffect(() => {
    const read = (navigator as Navigator & { getBattery?: () => Promise<Battery> }).getBattery
    if (!read) return
    let battery: Battery | null = null
    let gone = false
    const update = () => { if (battery) setOnBattery(!battery.charging) }
    void read.call(navigator).then(found => {
      if (gone) return
      battery = found
      found.addEventListener("chargingchange", update)
      update()
    }).catch(() => {})
    return () => { gone = true; battery?.removeEventListener("chargingchange", update) }
  }, [])
  return onBattery
}
