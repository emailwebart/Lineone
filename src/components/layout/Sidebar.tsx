import Link from "next/link";
import {
  Home,
  Users,
  Building,
  ShoppingCart,
  DollarSign,
  FileText,
  Settings,
  Package,
} from "lucide-react";
import {
  Tooltip,
  TooltipContent,
  TooltipProvider,
  TooltipTrigger,
} from "@/components/ui/tooltip";
import type { UserRole } from "@/lib/types";

const navItems = [
    { href: "/dashboard", icon: Home, label: "Dashboard", roles: ['admin', 'it', 'viewer'] },
    { href: "/vendors", icon: Building, label: "Vendors", roles: ['admin', 'it', 'viewer'] },
    { href: "/clients", icon: Users, label: "Clients", roles: ['admin', 'it', 'viewer'] },
    { href: "/purchases", icon: ShoppingCart, label: "Purchases", roles: ['admin', 'it', 'viewer'] },
    { href: "/sales", icon: DollarSign, label: "Sales", roles: ['admin', 'it', 'viewer'] },
    { href: "/reports", icon: FileText, label: "Reports", roles: ['admin', 'it', 'viewer'] },
    { href: "/settings", icon: Settings, label: "Settings", roles: ['admin'] },
];


export default function Sidebar({ userRole }: { userRole: UserRole }) {
  const accessibleNavItems = navItems.filter(item => item.roles.includes(userRole));
    
  return (
    <aside className="fixed inset-y-0 left-0 z-10 hidden w-14 flex-col border-r bg-background sm:flex">
      <TooltipProvider>
        <nav className="flex flex-col items-center gap-4 px-2 sm:py-5">
          <Link
            href="#"
            className="group flex h-9 w-9 shrink-0 items-center justify-center gap-2 rounded-full bg-primary text-lg font-semibold text-primary-foreground md:h-8 md:w-8 md:text-base"
          >
            <Package className="h-4 w-4 transition-all group-hover:scale-110" />
            <span className="sr-only">Lineone</span>
          </Link>

          {accessibleNavItems.map(({ href, icon: Icon, label }) => (
            <Tooltip key={href}>
              <TooltipTrigger asChild>
                <Link
                  href={href}
                  className="flex h-9 w-9 items-center justify-center rounded-lg text-muted-foreground transition-colors hover:text-foreground md:h-8 md:w-8"
                >
                  <Icon className="h-5 w-5" />
                  <span className="sr-only">{label}</span>
                </Link>
              </TooltipTrigger>
              <TooltipContent side="right">{label}</TooltipContent>
            </Tooltip>
          ))}
        </nav>
        <nav className="mt-auto flex flex-col items-center gap-4 px-2 sm:py-5">
            {/* Additional items like settings can go here if needed */}
        </nav>
      </TooltipProvider>
    </aside>
  );
}
