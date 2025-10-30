"use client"

import Link from "next/link";
import { usePathname } from 'next/navigation';
import {
  Home,
  Users,
  Building,
  ShoppingCart,
  DollarSign,
  FileText,
  Settings,
  Package,
  ArrowRightLeft
} from "lucide-react";
import {
  Tooltip,
  TooltipContent,
  TooltipProvider,
  TooltipTrigger,
} from "@/components/ui/tooltip";
import { cn } from "@/lib/utils";
import type { UserRole } from "@/lib/types";

const navItems = [
    { href: "/dashboard", icon: Home, label: "Dashboard", roles: ['admin', 'it', 'viewer'] },
    { href: "/transactions", icon: ArrowRightLeft, label: "Transactions", roles: ['admin', 'it', 'viewer'] },
    { href: "/vendors", icon: Building, label: "Vendors", roles: ['admin', 'it', 'viewer'] },
    { href: "/clients", icon: Users, label: "Clients", roles: ['admin', 'it', 'viewer'] },
    { href: "/purchases", icon: ShoppingCart, label: "Purchases", roles: ['admin', 'it', 'viewer'] },
    { href: "/sales", icon: DollarSign, label: "Sales", roles: ['admin', 'it', 'viewer'] },
    { href: "/reports", icon: FileText, label: "Reports", roles: ['admin', 'it', 'viewer'] },
    { href: "/settings", icon: Settings, label: "Settings", roles: ['admin'] },
];

export default function Sidebar({ userRole }: { userRole: UserRole }) {
  const pathname = usePathname();
  const accessibleNavItems = navItems.filter(item => item.roles.includes(userRole));
    
  return (
    <aside className="fixed inset-y-0 left-0 z-10 hidden w-14 flex-col border-r bg-background sm:flex">
      <TooltipProvider>
        <nav className="flex flex-col items-center gap-4 px-2 sm:py-5">
          <Link
            href="/dashboard"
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
                  className={cn(
                    "flex h-9 w-9 items-center justify-center rounded-lg text-muted-foreground transition-colors hover:text-foreground md:h-8 md:w-8",
                    pathname.startsWith(href) && href !== '/dashboard' && "bg-accent text-accent-foreground",
                    pathname === href && href === '/dashboard' && "bg-accent text-accent-foreground"
                  )}
                >
                  <Icon className="h-5 w-5" />
                  <span className="sr-only">{label}</span>
                </Link>
              </TooltipTrigger>
              <TooltipContent side="right">{label}</TooltipContent>
            </Tooltip>
          ))}
        </nav>
      </TooltipProvider>
    </aside>
  );
}
