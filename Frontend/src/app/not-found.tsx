import { FullPage, NotFound } from "@/components/states";

// URL の形が違うとき（どの画面にも当たらない）の 404。
export default function NotFoundPage() {
  return <FullPage><NotFound /></FullPage>;
}
