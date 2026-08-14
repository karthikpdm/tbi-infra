import '@aws-amplify/ui-react-storage/styles.css';
import './App.css';
import config from '../amplify_outputs.json';
import {Amplify} from 'aws-amplify';
import logo from "./assets/logo.png"; 
import {
  Authenticator,
  useAuthenticator,
} from '@aws-amplify/ui-react';
import {
  BrowserRouter,
  Routes,
  Route,
  Navigate,
  useNavigate,
  useLocation,
} from 'react-router-dom';

import { CSSProperties } from "react";

import { UserContext } from './context/UserContext';
import { Toaster } from 'react-hot-toast';
import { MyStorageBrowser } from './components/MyStorageBrowser';
import { SecureSharePage } from './components/secureSharePage';
import { ExternalLoginPage } from './components/ExternalLoginPage';
import { useEffect, useMemo,  useState } from 'react';
import React from 'react';
import { fetchAuthSession } from "aws-amplify/auth";
import { Hub } from 'aws-amplify/utils';
import { ReactNode } from "react";
import { AccessResolver } from './components/utils/AccessResolver';
import Navbar from './components/navbar/navbar'
import { UploadProvider } from './context/UploadContext';
import { signInWithRedirect } from 'aws-amplify/auth';
Amplify.configure(config);


/* -----------------------------------------
   Auth Guard for External Users (Session Token Based)
------------------------------------------ */
function RequireExternalAuth({ children }: { children: ReactNode}) {
  const navigate = useNavigate();
  const location = useLocation();
  const [isChecking, setIsChecking] = React.useState(true);
  const [isAuthenticated, setIsAuthenticated] = React.useState(false);




  useEffect(() => {
    const checkAuth = () => {
      try {
        const token = localStorage.getItem('external_access_token');
        const expiry = localStorage.getItem('external_token_expiry');

        if (!token || !expiry) {
          throw new Error('No session');
        }

        // Check if token expired
        if (Date.now() > parseInt(expiry)) {
          // Clear expired session
          localStorage.removeItem('external_access_token');
          localStorage.removeItem('external_token_expiry');
          localStorage.removeItem('external_user_email');
          throw new Error('Session expired');
        }

        setIsAuthenticated(true);
      } catch {
        const fullUrl = location.pathname + location.search;
      navigate(
        `/external-login?redirect=${encodeURIComponent(fullUrl)}`,
        { replace: true }
      );

      } finally {
        setIsChecking(false);
      }
    };

    checkAuth();
  }, [navigate, location]);

  if (isChecking) {
    return (
      <div style={{ display: 'flex', justifyContent: 'center', alignItems: 'center', height: '100vh' }}>
        <div>Loading...</div>
      </div>
    );
  }

  return isAuthenticated ? children : null;
}

/* -----------------------------------------
   Auth Guard
------------------------------------------ */
function RequireAuth({ children }: { children: ReactNode }) {
  const { authStatus } = useAuthenticator((context) => [context.authStatus]);
  const location = useLocation();

  if (authStatus === 'configuring') {
    return (
      <div style={{
        display: 'flex',
        justifyContent: 'center',
        alignItems: 'center',
        height: '100vh'
      }}>
        {/* Loading... */}
      </div>
    );
  }
  if (authStatus !== 'authenticated') {
    const from = location.pathname + location.search;
    return <Navigate to="/login" replace state={{ from }} />;
  }

  return children;
}

function safeEncodeRedirect(path: string) {
  // Optional hardening: encode to avoid weird state encoding edge cases in some OAuth flows.
  // Keeps it URL safe (no + / =).
  const b64 = btoa(unescape(encodeURIComponent(path)));
  return "r=" + b64.replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
}

function safeDecodeRedirect(state: string) {
  try {
    if (!state) return null;
    if (!state.startsWith("r=")) return state; // if you ever passed raw paths
    const b64 = state.slice(2).replace(/-/g, "+").replace(/_/g, "/");
    // pad base64
    const pad = b64.length % 4;
    const padded = pad ? b64 + "=".repeat(4 - pad) : b64;
    return decodeURIComponent(escape(atob(padded)));
  } catch {
    return null;
  }
}

/* -----------------------------------------
   Login Page
------------------------------------------ */
const styles: {
  page: CSSProperties;
  card: CSSProperties;
  subtext: CSSProperties;
  button: CSSProperties;
  msIcon: CSSProperties;
  divider: CSSProperties;
  logo: CSSProperties;
  iconWrapper: CSSProperties;
  buttonText: CSSProperties
} = {
  page: {
    display: "flex",
    justifyContent: "center",
    alignItems: "center",
    height: "100vh",
    width: "100%",
    background: "linear-gradient(135deg, #e6ecf3, #d8e0ea)",
  },

  card: {
    width: "420px",
    maxWidth: "90%",
    padding: "40px 32px",
    borderRadius: "20px",
    background: "#f3f6fa",
    boxShadow: "0 10px 30px rgba(0,0,0,0.1)",
    display: "flex",
    flexDirection: "column", // ✅ now valid
    justifyContent: "center",
  },

  subtext: {
    color: "#5b6b7f",
    fontSize: "14px",
    marginBottom: "24px",
    textAlign: "center",
  },  
    iconWrapper: {
      position: "absolute",   
      left: "12px",
      display: "flex",
      alignItems: "center",
    },

    buttonText: {
      width: "100%",
      textAlign: "center",
    },


    button: {
      display: "flex",
      alignItems: "center",
      justifyContent: "center",
      gap: "12px",
      width: "100%",
      padding: "14px",
      borderRadius: "12px",
      border: "none",
      cursor: "pointer",
      backgroundColor: "#1673b1",
      color: "white",
      fontWeight: 600,
      fontSize: "14px",
      transition: "all 0.2s ease",
  },
  msIcon: {
    display: "grid",
    gridTemplateColumns: "repeat(2, 8px)",
    gridTemplateRows: "repeat(2, 8px)",
    gap: "2px",
    padding: "6px",
    background: "white",
    borderRadius: "4px",
  },

  divider: {
    margin: "24px 0",
    borderTop: "1px solid #d1d5db",
  },
  logo: {
    width: "140px",
    margin: "0 auto 20px auto",
    display: "block"
  }

};
function LoginPage() {
  const navigate = useNavigate();
  const location = useLocation();
  const [loading, setLoading] = useState(false);

  const from = useMemo(() => {
    const s = (location.state as any)?.from;
    return typeof s === "string" && s.startsWith("/") ? s : "/personal";
  }, [location.state]);

  useEffect(() => {
    sessionStorage.setItem("postAuthRedirect", from);
  }, [from]);


useEffect(() => {
  const unsub = Hub.listen("auth", ({ payload }) => {

    if (payload?.event === "signedIn") {
      const target =
        (sessionStorage.getItem("postAuthRedirect") || from) as string;

      navigate(
        target.startsWith("/") ? target : "/personal",
        { replace: true }
      );
    }

    if (payload?.event === "customOAuthState") {
      const decoded = safeDecodeRedirect(payload.data);
      if (decoded && decoded.startsWith("/")) {
        navigate(decoded, { replace: true });
      }
    }
  });

  return () => unsub();
}, [navigate, from]);

  const loginWithAzure = async () => {
  // try {
  //   const session = await fetchAuthSession();

  //   if (session?.tokens?.idToken) {
  //     // ✅ already logged in → skip SSO
  //     navigate("/personal", { replace: true });
  //     return;
  //   }
  // } catch {
  //   // not logged in → continue
  // }

  setLoading(true);

  const redirectTarget =
    (sessionStorage.getItem("postAuthRedirect") || from) as string;

  signInWithRedirect({
    provider: { custom: import.meta.env.VITE_DEMS_AZURE_AD_NAME },
    customState: safeEncodeRedirect(redirectTarget),
  });
};



  return (
  <div style={styles.page}>
    <div style={styles.card}>
      
      <img src={logo} alt="Company Logo" style={styles.logo} />

      <p style={styles.subtext}>
        Use your corporate Microsoft account.
      </p>
     <button
        onClick={loginWithAzure}
        disabled={loading}
        style={styles.button}
        onMouseEnter={(e) => {
          e.currentTarget.style.backgroundColor = "#125a8c";
          e.currentTarget.style.transform = "translateY(-1px)";
          e.currentTarget.style.boxShadow = "0 6px 16px rgba(0,0,0,0.15)";
        }}
        onMouseLeave={(e) => {
          e.currentTarget.style.backgroundColor = "#1673b1";
          e.currentTarget.style.transform = "translateY(0)";
          e.currentTarget.style.boxShadow = "none";
        }}
        onMouseDown={(e) => {
          e.currentTarget.style.transform = "scale(0.98)";
        }}
        onMouseUp={(e) => {
          e.currentTarget.style.transform = "translateY(-1px)";
        }}
      >
        <div style={styles.iconWrapper}>
          <div style={styles.msIcon}>
            <div style={{ background: "#f35325" }} />
            <div style={{ background: "#81bc06" }} />
            <div style={{ background: "#05a6f0" }} />
            <div style={{ background: "#ffba08" }} />
          </div>
        </div>

        <span style={styles.buttonText}>
          {loading ? "Redirecting..." : "Login with SSO"}
        </span>
      </button>


      <hr style={styles.divider} />
    </div>
  </div>
);
}


const asString = (v: unknown): string => {
  if (typeof v === 'string') return v;
  if (typeof v === 'number' || typeof v === 'boolean') return String(v);
  return ''; // for objects/arrays/undefined
};

const asStringArray = (v: unknown): string[] => {
  if (Array.isArray(v)) return v.map(asString).filter(Boolean);

  if (typeof v === 'string') {
      const trimmed = v.trim();

      // handle JSON string array: '["DEM-Administrator"]'
      if (trimmed.startsWith('[')) {
        try {
          const parsed = JSON.parse(trimmed);
          if (Array.isArray(parsed)) {
            return parsed.map(asString).filter(Boolean);
          }
        } catch {
          // fall through if JSON.parse fails
        }
      }

      return [v];
    }

  return [];
};


type UserInfo = {
  email: string;
  user_name: string;
  user_id: string;
  cognitoUsername: string;
  cognitoGroups: string[];
  customRoles: string[];
};


const hasFederatedIdentities = (identities: unknown): boolean => {
  if (Array.isArray(identities)) return identities.length > 0;
  if (typeof identities === 'string') {
    try {
      const parsed = JSON.parse(identities);
      return Array.isArray(parsed) && parsed.length > 0;
    } catch {
      return false;
    }
  }
  return false;
};

async function getUserFromToken(): Promise<UserInfo> {
  const session = await fetchAuthSession();
  const payload = session.tokens?.idToken?.payload ?? {};

  const identities = (payload as any).identities;
  const isFederated = hasFederatedIdentities(identities);

  const email = asString((payload as any).email);

  const given = asString((payload as any).given_name);
  const family = asString((payload as any).family_name);
  const fullName = `${given} ${family}`.trim();

  const displayName =
    asString((payload as any).name) ||
    asString((payload as any).preferred_username) ||
    fullName ||
    email;


  const cognitoGroups = asStringArray((payload as any)['cognito:groups']);
  const customRolesRaw = asStringArray((payload as any)['custom:roles']);

  const effectiveRoles = customRolesRaw.length > 0 ? customRolesRaw : cognitoGroups;


  return {
    email,
    user_name: isFederated ? displayName : (fullName || email),
    user_id: asString((payload as any).sub),
    cognitoUsername: asString((payload as any)['cognito:username']),
    cognitoGroups,
    customRoles:effectiveRoles
  };
}


/* -----------------------------------------
   Authenticated App Area
------------------------------------------ */
function AuthenticatedApp() {
  const { signOut } = useAuthenticator((context) => [context.user]);

const [userInfo, setUserInfo] = useState<UserInfo>({
    email: '',
    user_name: '',
    user_id: '',
    cognitoUsername: '',
    cognitoGroups: [],
    customRoles: []
  });


  useEffect(() => {
    getUserFromToken().then(res => setUserInfo(res))
  },[])
  return (
    <UserContext.Provider value={{ userInfo, signOut }}>
      <UploadProvider>
        <Toaster
          position="top-right"
          toastOptions={{
            duration: 4000,
            style: {
              borderRadius: "12px",
              background: "#252222",
              color: "#fff",
              padding: "16px",
            },
          }}
        />
        <Navbar/>
        <Routes>
          {/* Prevent logged-in users from visiting login */}
          <Route path="/login" element={<Navigate to="/personal" replace />} />

          {/* Default route */}
          <Route path="/" element={<Navigate to="/personal" replace />} />

          {/* Secure share route (NOT wrapped in RequireAuth) */}
          <Route path="/secure-view" element={<SecureSharePage />} />
          <Route
            path="/access/:caseId"
            element={
              <RequireAuth>
                <AccessResolver />
              </RequireAuth>
            }
          />

          {/* Protected pages */}
          <Route
            path="/personal"
            element={
              <RequireAuth>
                <MyStorageBrowser />
              </RequireAuth>
            }
          />
        <Route
          path="/temp"
          element={
            <RequireAuth>
              <MyStorageBrowser />
            </RequireAuth>
          }
        />

          <Route
            path="/shared"
            element={
              <RequireAuth>
                <MyStorageBrowser />
              </RequireAuth>
            }
          />

          <Route
            path="/received"
            element={
              <RequireAuth>
                <MyStorageBrowser />
              </RequireAuth>
            }
          />

          <Route
            path="/admin"
            element={
              <RequireAuth>
                <MyStorageBrowser />
              </RequireAuth>
            }
          />
          <Route
            path="/admin-cases-control"
            element={
              <RequireAuth>
                <MyStorageBrowser />
              </RequireAuth>
            }
          />

          {/* Fallback */}
          <Route path="*" element={<Navigate to="/personal" replace />} />
        </Routes>
      </UploadProvider>
    </UserContext.Provider>
  );
}

/* -----------------------------------------
   Root App
------------------------------------------ */
function App() {
  return (
    <BrowserRouter>
      <Routes>
        {/* Routes OUTSIDE Authenticator.Provider (no Cognito UI) - MUST come FIRST */}
        <Route path="/external-login" element={<ExternalLoginPage />} />
        
        {/* Secure share route - uses external auth (OTP) - MUST come BEFORE wildcard */}
        <Route 
          path="/secure-view" 
          element={
            <RequireExternalAuth>
              <SecureSharePage />
            </RequireExternalAuth>
          } 
        />

        {/* Routes INSIDE Authenticator.Provider (Cognito auth) */}
        <Route path="/login" element={
          <Authenticator.Provider>
            <LoginPage />
          </Authenticator.Provider>
        } />

        {/* All internal routes go through AuthenticatedApp which has nested Routes */}
        <Route path="/*" element={
          <Authenticator.Provider>
            <AuthenticatedApp />
          </Authenticator.Provider>
        } />
      </Routes>
    </BrowserRouter>
  );
}

export default App;