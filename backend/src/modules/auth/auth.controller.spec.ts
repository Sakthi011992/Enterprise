import { BadRequestException } from '@nestjs/common';
import { LoginMethod } from '@prisma/client';
import { AuthController } from './auth.controller';
import { AuthService } from './auth.service';
import { DeviceAuthService } from './device-auth.service';
import { LoginMethodService } from '../login-method/login-method.service';

function setup(assertEnabled: () => Promise<void>) {
  const auth = { login: jest.fn(async () => ({ accessToken: 't' })) };
  const loginMethods = { assertEnabled: jest.fn(assertEnabled) };
  const controller = new AuthController(
    auth as unknown as AuthService,
    loginMethods as unknown as LoginMethodService,
    {} as DeviceAuthService,
  );
  return { controller, auth, loginMethods };
}

describe('AuthController.login STATIC gate', () => {
  const dto = { username: 'admin', password: 'secret' };

  it('refuses login without checking the password when STATIC is disabled', async () => {
    const { controller, auth, loginMethods } = setup(async () => {
      throw new BadRequestException('Login method STATIC is not enabled');
    });
    await expect(controller.login(dto)).rejects.toBeInstanceOf(BadRequestException);
    expect(loginMethods.assertEnabled).toHaveBeenCalledWith(LoginMethod.STATIC);
    expect(auth.login).not.toHaveBeenCalled();
  });

  it('proceeds to AuthService.login when STATIC is enabled (or its row is missing)', async () => {
    const { controller, auth } = setup(async () => undefined);
    await expect(controller.login(dto)).resolves.toEqual({ accessToken: 't' });
    expect(auth.login).toHaveBeenCalledWith('admin', 'secret');
  });
});
