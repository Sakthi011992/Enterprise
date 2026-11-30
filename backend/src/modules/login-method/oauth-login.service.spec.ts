import { BadRequestException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { LoginMethod } from '@prisma/client';
import { AuthService } from '../auth/auth.service';
import { LoginMethodService } from './login-method.service';
import { OAuthLoginService } from './oauth-login.service';
import { OAuthRepository } from './oauth.repository';

const mockVerifyIdToken = jest.fn();
jest.mock('google-auth-library', () => ({
  OAuth2Client: jest.fn().mockImplementation(() => ({ verifyIdToken: mockVerifyIdToken })),
}));

function setup(assertEnabled: jest.Mock) {
  const repo = {
    findAccountUser: jest.fn(),
    findUserByEmail: jest.fn(),
    findDefaultTenant: jest.fn(),
    findRoleIdByName: jest.fn(),
    createUser: jest.fn(),
    createAccount: jest.fn(),
  };
  const user = { id: 'u1', tenantId: 't1', isActive: true, deletedAt: null };
  repo.findAccountUser.mockResolvedValue({ user });
  const auth = { completeLogin: jest.fn(async () => ({ accessToken: 'tok' })) };
  const config = { get: jest.fn(() => 'client-id') };
  const svc = new OAuthLoginService(
    repo as unknown as OAuthRepository,
    auth as unknown as AuthService,
    config as unknown as ConfigService,
    { assertEnabled } as unknown as LoginMethodService,
  );
  return { svc, repo, auth };
}

describe('OAuthLoginService.loginWithGoogleToken', () => {
  beforeEach(() => {
    mockVerifyIdToken.mockReset();
    mockVerifyIdToken.mockResolvedValue({ getPayload: () => ({ sub: 'g1', email: 'a@b.com' }) });
  });

  it.each(['disabled', 'missing row'])(
    'rejects before verifying the token or touching users when GOOGLE is %s',
    async () => {
      const assertEnabled = jest.fn().mockRejectedValue(new BadRequestException('Login method GOOGLE is not enabled'));
      const { svc, repo, auth } = setup(assertEnabled);

      await expect(svc.loginWithGoogleToken('id-token')).rejects.toBeInstanceOf(BadRequestException);

      expect(assertEnabled).toHaveBeenCalledWith(LoginMethod.GOOGLE);
      expect(mockVerifyIdToken).not.toHaveBeenCalled();
      expect(repo.findAccountUser).not.toHaveBeenCalled();
      expect(repo.findUserByEmail).not.toHaveBeenCalled();
      expect(repo.createUser).not.toHaveBeenCalled();
      expect(repo.createAccount).not.toHaveBeenCalled();
      expect(auth.completeLogin).not.toHaveBeenCalled();
    },
  );

  it('verifies the token and logs in when GOOGLE is enabled', async () => {
    const { svc, repo, auth } = setup(jest.fn().mockResolvedValue(undefined));

    await expect(svc.loginWithGoogleToken('id-token')).resolves.toEqual({ accessToken: 'tok' });

    expect(mockVerifyIdToken).toHaveBeenCalledWith({ idToken: 'id-token', audience: 'client-id' });
    expect(repo.findAccountUser).toHaveBeenCalledWith(LoginMethod.GOOGLE, 'g1');
    expect(auth.completeLogin).toHaveBeenCalledWith('u1', 't1');
  });
});
