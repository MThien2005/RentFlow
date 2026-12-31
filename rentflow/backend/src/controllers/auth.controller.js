
function getMe(req, res) {
  const user = req.businessUser;
  return res.status(200).json({
    success: true,
    data: {
      firebaseUid: user.firebaseUid,
      userId: user.userId,
      userDocumentId: user.userDocumentId,
      role: user.role,
      displayName: user.displayName,
      ownerId: user.ownerId,
      tenantProfiles: user.tenantProfiles,
      ownerIds: user.ownerIds || [],
      manager: user.manager,
    },
  });
}

module.exports = { getMe };
