import LoginForm from './login-form'
import { Package } from 'lucide-react'

export default function LoginPage() {
  return (
    <div className="w-full lg:grid lg:min-h-[100vh] lg:grid-cols-2 xl:min-h-[100vh]">
      <div className="flex items-center justify-center py-12">
        <div className="mx-auto grid w-[350px] gap-6">
          <div className="grid gap-2 text-center">
            <h1 className="text-3xl font-bold font-headline">Login</h1>
            <p className="text-balance text-muted-foreground">
              Enter your email below to login to your account
            </p>
          </div>
          <LoginForm />
        </div>
      </div>
      <div className="hidden bg-muted lg:flex lg:items-center lg:justify-center lg:flex-col lg:bg-primary">
         <div className="flex items-center gap-2 text-primary-foreground mb-4">
            <Package className="h-8 w-8" />
            <h1 className="text-3xl font-bold font-headline">Lineone Operations Center</h1>
        </div>
        <p className="text-primary-foreground/80">The central hub for managing VOIP minutes brokerage.</p>
      </div>
    </div>
  )
}
