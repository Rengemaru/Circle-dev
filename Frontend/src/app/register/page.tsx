import { Suspense } from "react";
import RegisterScreen from "./RegisterScreen";

export default function RegisterPage() {
  return (
    <Suspense fallback={null}>
      <RegisterScreen />
    </Suspense>
  );
}
