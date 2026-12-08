import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsBoolean, IsEmail, IsIn, IsNotEmpty, IsOptional, IsString, MaxLength, MinLength } from 'class-validator';

export class PlatformLoginDto {
  @ApiProperty({ example: 'superadmin@platform.local' })
  @IsString()
  @IsNotEmpty()
  @MaxLength(200)
  email: string;

  @ApiProperty()
  @IsString()
  @IsNotEmpty()
  @MaxLength(200)
  password: string;
}

export class PlatformVerifyDto {
  @ApiProperty()
  @IsString()
  @IsNotEmpty()
  challenge: string;

  @ApiProperty({ example: '123456' })
  @IsString()
  @IsNotEmpty()
  @MaxLength(12)
  code: string;

  @ApiPropertyOptional({ description: 'Trust this browser for 12 hours' })
  @IsOptional()
  @IsBoolean()
  trustBrowser?: boolean;
}

export class PlatformRefreshDto {
  @ApiProperty()
  @IsString()
  @IsNotEmpty()
  refreshToken: string;
}

export class CreatePlatformUserDto {
  @ApiProperty()
  @IsEmail()
  email: string;

  @ApiProperty()
  @IsString()
  @IsNotEmpty()
  @MaxLength(120)
  name: string;

  @ApiProperty()
  @IsString()
  @MinLength(8)
  @MaxLength(100)
  password: string;

  @ApiProperty({ enum: ['SUPER_ADMIN', 'SUPPORT'] })
  @IsIn(['SUPER_ADMIN', 'SUPPORT'])
  role: 'SUPER_ADMIN' | 'SUPPORT';
}
