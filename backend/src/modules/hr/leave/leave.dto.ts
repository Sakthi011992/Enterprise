import { ApiPropertyOptional } from '@nestjs/swagger';
import { IsInt, IsNumber, IsOptional, IsString, Matches, Max, MaxLength, Min } from 'class-validator';

const DATE = /^\d{4}-\d{2}-\d{2}$/;

export class ListLeaveQueryDto {
  @ApiPropertyOptional({ description: 'Comma separated: PENDING,APPROVED,DECLINED,CANCELLED' }) @IsOptional() @IsString() status?: string;
  @ApiPropertyOptional() @IsOptional() @IsString() @Matches(DATE) from?: string;
  @ApiPropertyOptional() @IsOptional() @IsString() @Matches(DATE) to?: string;
}

export class DeclineLeaveDto {
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(200) reason?: string;
}

export class BalancesQueryDto {
  @ApiPropertyOptional({ description: 'Leave year (named after the calendar year it starts in)' }) @IsOptional() @IsInt() @Min(2000) @Max(2100) year?: number;
}

export class AdjustBalanceDto {
  @IsString() typeKey!: string;
  /** The new total manual adjustment (+/-) for the year. */
  @IsNumber({ maxDecimalPlaces: 1 }) @Min(-366) @Max(366) adjusted!: number;
  @IsString() @MaxLength(200) reason!: string;
  @ApiPropertyOptional() @IsOptional() @IsInt() @Min(2000) @Max(2100) year?: number;
}
