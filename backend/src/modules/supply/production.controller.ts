import { Body, Controller, Delete, Get, Param, Post, Put, Query } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { Can } from '../../common/decorators/can.decorator';
import { AuthUser, CurrentUser } from '../../common/decorators/current-user.decorator';
import { ProductionBatchDto, ProductionListQueryDto, RecipeDto } from './dto/supply.dto';
import { ProductionService } from './production.service';

/** Production recipes and batches of the central kitchen (PLAN 2.5). All routes need `supply.production`. */
@ApiTags('supply')
@ApiBearerAuth()
@Controller('supply')
export class ProductionController {
  constructor(private readonly production: ProductionService) {}

  @Get('recipes')
  @Can('supply.production', 'VIEW')
  listRecipes() {
    return this.production.listRecipes();
  }

  @Post('recipes')
  @Can('supply.production', 'EDIT')
  createRecipe(@Body() dto: RecipeDto, @CurrentUser() auth: AuthUser) {
    return this.production.createRecipe(dto, auth);
  }

  @Put('recipes/:id')
  @Can('supply.production', 'EDIT')
  updateRecipe(@Param('id') id: string, @Body() dto: RecipeDto, @CurrentUser() auth: AuthUser) {
    return this.production.updateRecipe(id, dto, auth);
  }

  @Delete('recipes/:id')
  @Can('supply.production', 'EDIT')
  deleteRecipe(@Param('id') id: string, @CurrentUser() auth: AuthUser) {
    return this.production.deactivateRecipe(id, auth);
  }

  @Get('production')
  @Can('supply.production', 'VIEW')
  listBatches(@Query() q: ProductionListQueryDto, @CurrentUser() auth: AuthUser) {
    return this.production.listBatches(q, auth);
  }

  @Post('production')
  @Can('supply.production', 'EDIT')
  recordBatch(@Body() dto: ProductionBatchDto, @CurrentUser() auth: AuthUser) {
    return this.production.recordBatch(dto, auth);
  }

  @Get('production/:id')
  @Can('supply.production', 'VIEW')
  getBatch(@Param('id') id: string, @CurrentUser() auth: AuthUser) {
    return this.production.getBatch(id, auth);
  }
}
