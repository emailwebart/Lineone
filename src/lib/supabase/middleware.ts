import { createServerClient, type CookieOptions } from '@supabase/auth-helpers-nextjs'
import { type NextRequest, type NextResponse } from 'next/server'
import type { Database } from '@/lib/database.types'

export const createClient = (req: NextRequest, res: NextResponse) => {
  return createServerClient<Database>(
    process.env.NEXT_PUBLIC_SUPABASE_URL!,
    process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!,
    {
      cookies: {
        get(name: string) {
          return req.cookies.get(name)?.value
        },
        set(name: string, value: string, options: CookieOptions) {
          req.cookies.set({
            name,
            value,
            ...options,
          })
          const response = res
          response.cookies.set({
            name,
            value,
            ...options,
          })
        },
        remove(name: string, options: CookieOptions) {
          req.cookies.set({
            name,
            value: '',
            ...options,
          })
          const response = res
          response.cookies.set({
            name,
            value: '',
            ...options,
          })
        },
      },
    }
  )
}
