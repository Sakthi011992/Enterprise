import { Controller, Get, Query, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import { IsInt, IsOptional, Max, Min } from 'class-validator';
import { Public } from '../../../common/decorators/public.decorator';
import { PlatformAuthGuard } from '../auth/platform-auth.guard';
import { RevenueService } from './revenue.service';

export class RevenueQueryDto {
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(2)
  @Max(36)
  months?: number;
}

@ApiTags('platform-revenue')
@ApiBearerAuth()
@Public()
@UseGuards(PlatformAuthGuard)
@Controller('platform/metrics')
export class RevenueController {
  constructor(private readonly revenue: RevenueService) {}

  @Get('revenue')
  get(@Query() q: RevenueQueryDto) {
    return this.revenue.metrics(q.months ?? 12);
  }
}
