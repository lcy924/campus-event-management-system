import { defineStore } from 'pinia'
import { getCurrentUser, loginRequest } from '../api/auth'
import { TOKEN_KEY, USER_KEY } from '../api/http'
import type { LoginPayload, UserProfile } from '../types'

function readStoredUser(): UserProfile | null {
  const raw = localStorage.getItem(USER_KEY)
  if (!raw) {
    return null
  }
  try {
    return JSON.parse(raw) as UserProfile
  } catch {
    localStorage.removeItem(USER_KEY)
    return null
  }
}

export const useAuthStore = defineStore('auth', {
  state: () => ({
    token: localStorage.getItem(TOKEN_KEY),
    user: readStoredUser(),
    initialized: false,
  }),

  getters: {
    isAuthenticated: (state): boolean => Boolean(state.token && state.user),
    isAdmin: (state): boolean => state.user?.role === 'ADMIN',
  },

  actions: {
    async login(payload: LoginPayload) {
      const result = await loginRequest(payload)
      this.token = result.token
      this.user = result.user
      localStorage.setItem(TOKEN_KEY, result.token)
      localStorage.setItem(USER_KEY, JSON.stringify(result.user))
    },

    async bootstrap() {
      if (this.initialized) {
        return
      }
      if (!this.token) {
        this.clearSession()
        this.initialized = true
        return
      }
      try {
        this.user = await getCurrentUser()
        localStorage.setItem(USER_KEY, JSON.stringify(this.user))
      } catch {
        this.clearSession()
      } finally {
        this.initialized = true
      }
    },

    clearSession() {
      this.token = null
      this.user = null
      localStorage.removeItem(TOKEN_KEY)
      localStorage.removeItem(USER_KEY)
    },
  },
})
