# A form with one control of every kind. Nothing is stored: create shows what
# the browser sent.
class OrdersController < ApplicationController
  def new
  end

  def create
    @order = params.permit(:name, :note, :city, :size, :gift_wrap, :newsletter, extras: [])
    @receipt = params[:receipt]
  end
end
